# social-app（bskyweb）—— 分层构建
#
# 改造目的：原先只有一个 golang 基础镜像，把 nvm 下载、Node 安装、yarn 装 158 个
# 依赖、编译 40 个语言包、Metro 打包、Go 编译全串在**一个 RUN 里**，而且
# `COPY . .` 排在 yarn 之前 —— 任何一行源码改动都会让依赖层失效，每次构建都要
# 重装全部依赖，整体约 20 分钟。
#
# 现在拆成四个阶段，各自独立缓存：
#   deps  只受 package.json / yarn.lock / patches / src/locale 影响
#   web   改业务代码时只重跑这一层（Metro 打包，省不掉）
#   go    只受 bskyweb/ 影响，go.mod 单独一层
#   运行时
#
# 依赖没变时，deps 与 go 的 mod 层直接命中缓存。
#
# 产物交接：yarn build-web → web-build/，post-web-build.js 把
# web-build/static/{js,css,media} 拷进 bskyweb/static/ 并生成
# bskyweb/templates/scripts.html；Go 侧用 //go:embed static/* templates/* 打包进
# 二进制。所以 go 阶段必须拿 web 阶段处理过的 bskyweb/，不能用宿主机的。
#
# 仍用 yarn：package.json 里 `resolutions` 是 yarn 专属字段，postinstall 依赖
# patch-package + 10 多个补丁，且没有 pnpm-lock —— 换 pnpm 会偏离锁定版本。

# ─────────────────────────────────────────────────────────────
# 1. JS 依赖
# ─────────────────────────────────────────────────────────────
FROM node:20-bullseye AS deps

WORKDIR /app
ENV DEBIAN_FRONTEND=noninteractive

# postinstall 是 `patch-package && yarn intl:compile`，所以补丁、lingui 配置和
# 语料必须在装依赖前就位，否则 postinstall 会失败。
# 这几样都远比业务代码稳定，放这里不影响缓存命中率。
COPY package.json yarn.lock ./
COPY patches/ ./patches/
COPY lingui.config.js ./
COPY src/locale/ ./src/locale/

RUN yarn install --frozen-lockfile --network-timeout 600000

# ─────────────────────────────────────────────────────────────
# 2. Web 打包（Metro）
# ─────────────────────────────────────────────────────────────
FROM node:20-bullseye AS web

WORKDIR /app
ENV DEBIAN_FRONTEND=noninteractive

ARG EXPO_PUBLIC_BUNDLE_IDENTIFIER
ENV EXPO_PUBLIC_BUNDLE_IDENTIFIER=${EXPO_PUBLIC_BUNDLE_IDENTIFIER:-dev}
ARG RENDER_GIT_COMMIT
ARG SENTRY_AUTH_TOKEN
ENV SENTRY_AUTH_TOKEN=${SENTRY_AUTH_TOKEN:-unknown}
ARG SENTRY_RELEASE
ENV SENTRY_RELEASE=$SENTRY_RELEASE
ARG SENTRY_DIST
ENV SENTRY_DIST=${SENTRY_DIST:-$RENDER_GIT_COMMIT}

COPY --from=deps /app/node_modules ./node_modules
COPY . .

# 清掉可能被带进来的上一次产物。这几个目录本身要保留（git 里只有 .gitkeep，
# 是 post-web-build.js 的 copyFileSync 目标，不存在会 ENOENT），只清内容。
RUN rm -rf web-build && \
    find bskyweb/static/js bskyweb/static/css bskyweb/static/media \
      -type f ! -name '.gitkeep' -delete 2>/dev/null || true

RUN echo "Using bundle identifier: $EXPO_PUBLIC_BUNDLE_IDENTIFIER" && \
    echo "EXPO_PUBLIC_BUNDLE_IDENTIFIER=$EXPO_PUBLIC_BUNDLE_IDENTIFIER" >> .env && \
    echo "EXPO_PUBLIC_BUNDLE_DATE=$(date -u +"%y%m%d%H")" >> .env && \
    yarn intl:build 2>&1 | tee i18n.log && \
    if grep -q "invalid syntax" i18n.log; then \
      echo "Found compilation errors!" && exit 1; \
    fi && \
    yarn build-web

# 产物落位自检：缺了就直接失败，别把空壳带进 Go 阶段
RUN test -d bskyweb/static/js && test -f bskyweb/templates/scripts.html

# ─────────────────────────────────────────────────────────────
# 3. Go 编译
# ─────────────────────────────────────────────────────────────
FROM golang:1.23-bullseye AS gobuild

ENV GODEBUG="netdns=go"
ENV GOOS="linux"
ENV GOARCH="amd64"
ENV CGO_ENABLED=1
ENV GOEXPERIMENT="loopvar"

WORKDIR /src/bskyweb

# go.mod / go.sum 单独一层：依赖没变时跳过整个下载
COPY bskyweb/go.mod bskyweb/go.sum ./
RUN go mod download && go mod verify

# 必须来自 web 阶段 —— 里面才有打包产物（go:embed 要用）
COPY --from=web /app/bskyweb ./

RUN go build -v -trimpath -tags timetzdata -o /bskyweb ./cmd/bskyweb

# ─────────────────────────────────────────────────────────────
# 4. 运行时
# ─────────────────────────────────────────────────────────────
FROM debian:bullseye-slim

ENV GODEBUG=netdns=go
ENV TZ=Etc/UTC
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install --yes --no-install-recommends \
      dumb-init \
      ca-certificates \
    && rm -rf /var/lib/apt/lists/*

ENTRYPOINT ["dumb-init", "--"]

WORKDIR /bskyweb
COPY --from=gobuild /bskyweb /usr/bin/bskyweb

CMD ["/usr/bin/bskyweb"]

LABEL org.opencontainers.image.source=https://github.com/bluesky-social/social-app
LABEL org.opencontainers.image.description="bsky.app Web App"
LABEL org.opencontainers.image.licenses=MIT
