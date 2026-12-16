# syntax=docker/dockerfile:1

# ---- Build stage: full Swift toolchain ----
FROM swift:6.2-jammy AS build

WORKDIR /app

# Copy the package and build the demo in release mode.
COPY . .
RUN swift build -c release --product RazorDemo

# ---- Runtime stage: Swift runtime on a slim Ubuntu 22.04 image ----
FROM swift:6.2-jammy-slim

# Foundation's URLSession (used by Fetch) needs libcurl at runtime, and the
# health check uses curl.
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates libcurl4 curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=build /app/.build/release/RazorDemo /app/RazorDemo

# Bind 0.0.0.0 inside the container so `-p` works.
ENV HOST=0.0.0.0
ENV PORT=3000
EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=3s --start-period=10s \
    CMD curl -fsS "http://127.0.0.1:${PORT}/api/hola" || exit 1

CMD ["/app/RazorDemo"]
