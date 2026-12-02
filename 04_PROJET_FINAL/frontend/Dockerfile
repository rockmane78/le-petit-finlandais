FROM nginx:1.27-alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY index.html /usr/share/nginx/html/index.html
# Leaflet (carte) servi par Nginx : la page ne depend d'aucun CDN
COPY vendor/ /usr/share/nginx/html/vendor/
EXPOSE 80
