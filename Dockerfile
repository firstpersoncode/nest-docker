FROM node:20.5.0

WORKDIR /app

COPY package*.json ./

RUN npm install

COPY . .

COPY .env .env

RUN npm run build

CMD [ "npm", "run", "start" ]