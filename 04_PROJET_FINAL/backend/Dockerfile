FROM node:22-alpine
WORKDIR /app
# Dependances d'abord (mise en cache de la couche npm)
COPY package.json ./
RUN npm install --omit=dev --no-audit --no-fund
COPY server.js ./
EXPOSE 3000
# Ne pas executer l'application en root
USER node
CMD ["node", "server.js"]
