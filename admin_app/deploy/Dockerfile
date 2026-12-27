# Garuda admin panel: the Flutter web build (`flutter build web --release`, copied to ./web
# next to this file) served by nginx. Built on the server by docker-compose.coolify.yml.
FROM nginx:1.27-alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY web /usr/share/nginx/html
