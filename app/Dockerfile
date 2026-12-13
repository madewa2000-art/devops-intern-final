# Pinned base image: never "latest", so builds are reproducible.
FROM nginx:1.27-alpine

ARG BUILD_SHA=dev
ARG ASSESSMENT_DATE=unknown

LABEL org.opencontainers.image.title="devops-intern-final" \
      org.opencontainers.image.source="https://github.com/madewa2000-art/devops-intern-final" \
      org.opencontainers.image.revision="${BUILD_SHA}"

# Our config replaces the stock one; drop the default site so only ours is served.
COPY nginx.conf /etc/nginx/nginx.conf
COPY index.html /usr/share/nginx/html/index.html
RUN rm -f /etc/nginx/conf.d/default.conf \
 && sed -i "s/__BUILD_SHA__/${BUILD_SHA}/g; s/__ASSESSMENT_DATE__/${ASSESSMENT_DATE}/g" \
      /usr/share/nginx/html/index.html /etc/nginx/nginx.conf

# The base image already has an unprivileged "nginx" user (uid 101).
USER nginx

EXPOSE 8080

# busybox wget ships with alpine, so no extra packages are needed.
HEALTHCHECK --interval=10s --timeout=2s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1
