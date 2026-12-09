# Etapa 1: compilar el proyecto con Maven (trae JDK 17)
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /app

# Copiamos el pom y el código fuente
COPY pom.xml .
COPY src ./src

# Compilamos y dejamos las dependencias en target/dependency
RUN mvn -B -DskipTests package dependency:copy-dependencies

# Etapa 2: ejecutar el servidor Java + nginx (sirve la web y el WebSocket)
FROM eclipse-temurin:17-jre
WORKDIR /app

# nginx sirve la web en el puerto público y reenvía /ws al servidor Java.
# gettext-base aporta envsubst para poner el $PORT de Render en la config.
RUN apt-get update \
    && apt-get install -y --no-install-recommends nginx gettext-base \
    && rm -rf /var/lib/apt/lists/* /etc/nginx/sites-enabled/default

# Copiamos el jar generado y las dependencias
COPY --from=build /app/target/chat-0.1.0-SNAPSHOT.jar app.jar
COPY --from=build /app/target/dependency ./dependency

# Web estática (Flutter compilada) y configuración de nginx
COPY web ./web
COPY nginx.conf.template /etc/nginx/templates/default.conf.template

# Render indica el puerto en PORT. Nginx escucha en PORT (público) y reenvía
# el WebSocket a Java en 8081 (interno). MONGODB_URI se configura como variable
# de entorno en Render (nunca en la imagen).
CMD ["sh", "-c", "PORT=8081 java -cp app.jar:dependency/* es.udit.chat.ServidorWebSocket & mkdir -p /etc/nginx/conf.d && envsubst '${PORT}' < /etc/nginx/templates/default.conf.template > /etc/nginx/conf.d/default.conf && nginx -g 'daemon off;'"]
