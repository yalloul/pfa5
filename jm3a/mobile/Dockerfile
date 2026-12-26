FROM debian:bookworm-slim AS flutter
ARG FLUTTER_VERSION=3.50.0
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
    && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:${PATH}" CI=true PUB_CACHE=/opt/pub-cache
RUN flutter config --no-analytics && flutter precache --web

WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN --mount=type=cache,target=/opt/pub-cache flutter pub get --enforce-lockfile
COPY lib/ lib/
COPY assets/ assets/
COPY web/ web/
ARG JM3A_DEMO=true
RUN --mount=type=cache,target=/opt/pub-cache \
    flutter build web --no-pub --release --no-web-resources-cdn --dart-define=JM3A_DEMO="${JM3A_DEMO}"

FROM nginx:1.28-alpine
COPY --from=flutter /app/build/web/ /usr/share/nginx/html/
