FROM python:3.12-slim AS build
WORKDIR /workspace

RUN pip install --no-cache-dir 'pillow>=11,<13'

COPY frontend/scripts/build.py frontend/scripts/build.py
COPY frontend/site.config.json frontend/site.config.json
COPY frontend/src frontend/src
COPY frontend/pharma/src frontend/pharma/src
COPY frontend/assets/illustrations frontend/assets/illustrations
COPY app/assets/legal app/assets/legal
COPY app/assets/illustrations/home app/assets/illustrations/home
COPY app/assets/brand/maneeo app/assets/brand/maneeo

ARG SITE_URL=https://maneeo.shop
ARG PHARMA_SITE_URL=https://pharma.maneeo.shop
RUN python -I frontend/scripts/build.py --release --site-url "$SITE_URL" --pharma-site-url "$PHARMA_SITE_URL"

FROM nginx:1.27-alpine
# nginx's stock mime.types has no .mjs, so ES modules such as vendor/qrcode.mjs
# were served as application/octet-stream and browsers refused to run them.
RUN sed -i -E 's#^([[:space:]]*application/javascript[[:space:]]+)js;#\1js mjs;#' /etc/nginx/mime.types \
 && grep -qE 'application/javascript[[:space:]]+js mjs;' /etc/nginx/mime.types
COPY frontend/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /workspace/frontend/dist/ /usr/share/nginx/html/
COPY --from=build /workspace/frontend/dist-pharma/ /usr/share/nginx/pharma/
