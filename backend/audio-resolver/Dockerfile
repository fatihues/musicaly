FROM node:22-alpine

RUN apk add --no-cache python3 py3-pip ffmpeg curl \
    && python3 -m venv /opt/yt-dlp \
    && /opt/yt-dlp/bin/pip install --no-cache-dir yt-dlp

WORKDIR /app

COPY package.json ./
COPY server.js ./

ENV PORT=8787
ENV YT_DLP_PATH=/opt/yt-dlp/bin/yt-dlp

EXPOSE 8787

CMD ["node", "server.js"]
