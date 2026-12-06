# syntax=docker/dockerfile:1
FROM oven/bun:{{BUN_VERSION}}-alpine AS web
WORKDIR /repo
COPY package.json bun.lock ./
COPY web/package.json web/package.json
RUN bun install --frozen-lockfile
COPY web web
RUN bun run build

FROM alpine:3.20 AS pb
ARG PB_VERSION={{PB_VERSION}}
ARG TARGETARCH
RUN apk add --no-cache ca-certificates unzip curl \
  && ARCH="${TARGETARCH:-}" \
  && if [ -z "$ARCH" ]; then case "$(uname -m)" in aarch64|arm64) ARCH=arm64 ;; *) ARCH=amd64 ;; esac; fi \
  && curl -fsSL -o /tmp/pb.zip "https://github.com/pocketbase/pocketbase/releases/download/v${PB_VERSION}/pocketbase_${PB_VERSION}_linux_${ARCH}.zip" \
  && unzip /tmp/pb.zip pocketbase -d /usr/local/bin \
  && chmod +x /usr/local/bin/pocketbase \
  && rm /tmp/pb.zip
WORKDIR /pb
COPY pb/pb_migrations /pb/pb_migrations
COPY pb/pb_hooks /pb/pb_hooks
COPY docker/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
EXPOSE 8090
ENTRYPOINT ["/entrypoint.sh"]

FROM pb AS app
COPY --from=web /repo/web/dist /pb/pb_public
