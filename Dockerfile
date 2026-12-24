FROM node:24-alpine
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY --chown=node:node server.js RESPONSE_DELAY ./
COPY --chown=node:node views/ views/
USER node
EXPOSE 3000
CMD ["node", "server.js"]
