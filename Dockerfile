# The image of the Campfire benchmark (basecamp/once-campfire-verification): plain HTTP, the Rails-style
# environment and the /rails/storage volumes mapped by docker/entrypoint.sh. Build: docker build -t
# once-campfire-agentica:app . (bench/README.md adds the revision label that a benchmark run checks).

# Change the version and the sha256 together, and the same pair in .github/workflows/ci.yml. The image is x86_64
# only (the release archive of linux-x86_64).
ARG AGENTICA_VERSION=0.40.0
# From the SHA256SUMS of the release.
ARG AGENTICA_SHA256=e1a2cf86af96533bafa8825b353515a9e465c16b5769a5db7998be464fa1c281
# The major version of Node that builds the assets: the one of .nvmrc (CI uses that file).
ARG NODE_VERSION=22

# The assets stage builds the stylesheet, the script and the names that the app imports (`make assets`,
# tools/assets.mjs). Git does not track them, and Node stays in this stage: the image has none. `npm ci` runs no
# install scripts (esbuild takes its binary from an optional dependency, sass is plain JavaScript), so the build is
# the one of CI.
FROM node:${NODE_VERSION}-slim AS assets
WORKDIR /app
COPY package.json package-lock.json .npmrc ./
RUN npm ci --ignore-scripts
COPY tools/assets.mjs ./tools/assets.mjs
COPY app ./app
COPY vendor ./vendor
# The script writes the two .agc files into src/campfire_web/, which it expects to be there.
RUN mkdir -p src/campfire_web public/assets \
 && node tools/assets.mjs

# Stage 1 holds the tools that must not reach the image: curl and git (`agentica install` fetches with git) and the C
# compiler that builds the native SQLite driver of agentica-db.
FROM debian:13-slim AS build
ARG AGENTICA_VERSION
ARG AGENTICA_SHA256

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git gcc libc6-dev \
 && rm -rf /var/lib/apt/lists/*

RUN archive="agentica-${AGENTICA_VERSION}-linux-x86_64.tar.gz" \
 && curl -fsSL -o "/tmp/$archive" \
      "https://github.com/agentica-lang/agentica/releases/download/${AGENTICA_VERSION}/$archive" \
 && echo "${AGENTICA_SHA256}  /tmp/$archive" | sha256sum -c - \
 && mkdir /opt/agentica \
 && tar -xzf "/tmp/$archive" -C /opt/agentica --strip-components=1

# The package cache, in a fixed folder (not under $HOME) so that stage 2 finds the native library at the same absolute
# path, whichever user runs the app.
ENV XDG_CACHE_HOME=/opt/agentica-cache

WORKDIR /app
COPY agentica.toml agentica.lock ./
# The packages of the lock go to deps/, checked against the hashes of the lock; nothing is fetched at run time.
RUN /opt/agentica/bin/agentica install

COPY campfire.agc ./
COPY src ./src
# The names of the built files, which the app imports (so they must be here before the compile).
COPY --from=assets /app/src/campfire_web/asset_names.agc /app/src/campfire_web/icons.agc ./src/campfire_web/
# Compiling a program that imports pkg/db/db builds the native SQLite driver (libdb_sqlite.so, from the C source of
# agentica-db) into the package cache, and the bytecode stores the absolute path of the library. The build fails if the
# library is not there: at run time a missing one would quietly leave the slower FFI driver. The app runs from this
# bytecode, not from source: a run from source computes the cache key with the C compiler, which stage 2 does not have.
# The grep proves that the path stored in the bytecode is the path that stage 2 copies the library to (same
# XDG_CACHE_HOME). The folders of the cache are made for root alone; the app runs as `campfire`.
RUN /opt/agentica/bin/agentica compile campfire.agc -o campfire.agcb \
 && test "$(find "$XDG_CACHE_HOME/agentica/pkg/native-build" -name libdb_sqlite.so | wc -l)" = 1 \
 && grep -aq "$XDG_CACHE_HOME/agentica/pkg/native-build/.*/libdb_sqlite.so" campfire.agcb \
 && grep -aq "$XDG_CACHE_HOME/agentica/pkg/native-prebuilt/.*/library.so" campfire.agcb \
 && chmod -R a+rX "$XDG_CACHE_HOME/agentica/pkg/native-build" "$XDG_CACHE_HOME/agentica/pkg/native-prebuilt"
# The icons of the installable app (tracked), then the built stylesheet, script and logos of stage 1: the image needs no Node.
COPY public ./public
COPY --from=assets /app/public/assets ./public/assets
# A compressed copy next to each stylesheet and script: Bond sends it to a client that takes gzip (and does not
# compress at run time). `-n` keeps the name and time out of the file so the build is the same each time, and `-k`
# keeps the original, which a client that does not take gzip gets. `gzip` keeps the time of change of the original, and
# Bond ignores a `.gz` that is older.
RUN find public/assets -type f \( -name '*.css' -o -name '*.js' \) -exec gzip -9 -k -n {} +

# Stage 2: the binary, the app and the native SQLite driver built in stage 1 (no compiler here). libsqlite3 is the
# database (the native driver and agentica-db open the system one) and libcrypt1 (already in the base) checks the bcrypt
# digests of a Rails Campfire. ca-certificates: the app itself reads from an S3 bucket by TLS.
FROM debian:13-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates libsqlite3-0 \
 && test -s /etc/ssl/certs/ca-certificates.crt \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 1000 --create-home --shell /usr/sbin/nologin campfire \
 && mkdir -p /rails/storage/db /rails/storage/files /rails/storage/logs \
 && chown -R campfire:campfire /rails/storage

COPY --from=build /opt/agentica/bin/agentica /usr/local/bin/agentica
COPY --from=build /app /app
# Only the native libraries of the package cache, at the path that the program looks them up in. `native` makes a
# missing library an error of `open` instead of a quiet fall back to the FFI driver.
COPY --from=build /opt/agentica-cache/agentica/pkg/native-build /opt/agentica-cache/agentica/pkg/native-build
# The passkeys (webauthn) are a prebuilt library that `agentica install` downloaded, kept in a folder of its own.
COPY --from=build /opt/agentica-cache/agentica/pkg/native-prebuilt /opt/agentica-cache/agentica/pkg/native-prebuilt
# XDG_CACHE_HOME must equal the value of stage 1: the bytecode holds the absolute path of the library.
ENV XDG_CACHE_HOME=/opt/agentica-cache AGENTICA_DB_SQLITE_DRIVER=native
# The garbage collector starts with a 32 MB heap: from the default one it collects every few requests, and the pauses
# cost about a third of the time of a busy server. 32 MB measured best (256 MB was slower). `docker run -e` overrides it.
ENV GC_INITIAL_HEAP_SIZE=33554432
COPY docker/entrypoint.sh /usr/local/bin/campfire-entrypoint

WORKDIR /app
ENV HOME=/home/campfire
EXPOSE 3000

# What a benchmark records of the image (docker image inspect): the Agentica release and the git revision of the app.
ARG AGENTICA_VERSION
ARG CAMPFIRE_REVISION=unknown
LABEL org.opencontainers.image.revision=$CAMPFIRE_REVISION com.agentica-lang.agentica.version=$AGENTICA_VERSION

# The entrypoint starts as root only to hand /rails/storage/db to the user (a bind mount keeps the owner of the
# host), then runs the app as `campfire`. With `--user` it runs as that user as it is. The app is PID 1: run with
# `--init` for a clean stop on SIGTERM.
ENTRYPOINT ["campfire-entrypoint"]
CMD ["agentica", "run", "--", "campfire.agcb"]
