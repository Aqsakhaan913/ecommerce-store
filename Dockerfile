# syntax=docker/dockerfile:1

# ---------- Stage 1: install deps & build the static bundle ----------
FROM node:22-alpine AS build
WORKDIR /app

# Install deps first so this layer is cached whenever only source changes
COPY package.json package-lock.json ./
RUN npm ci

# Build the production bundle
COPY . .
RUN npm run build

# ---------- Stage 2: serve the static bundle with nginx ----------
FROM nginx:1.31-alpine AS runtime

# Run as a non-root user (nginx-unprivileged style, but on the stock image).
# /var/run is a symlink to /run on Alpine; chown the real target explicitly.
RUN addgroup -S appgroup && adduser -S appuser -G appgroup \
    && mkdir -p /var/cache/nginx /run \
    && chown -R appuser:appgroup /var/cache/nginx /run /usr/share/nginx/html /etc/nginx \
    && sed -i 's#^pid\s\+.*#pid /tmp/nginx.pid;#' /etc/nginx/nginx.conf

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY security-headers.conf /etc/nginx/security-headers.conf
COPY --from=build /app/dist /usr/share/nginx/html

# nginx needs to bind <1024 unless we move the listen port; 8080 keeps the non-root user happy
EXPOSE 8080

USER appuser

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/healthz || exit 1

CMD ["nginx", "-g", "daemon off;"]
