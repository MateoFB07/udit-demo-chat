# Etapa 1: compilar el proyecto con Maven (trae JDK 17)
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /app

# Copiamos el pom y el código fuente
COPY pom.xml .
COPY src ./src

# Compilamos y dejamos las dependencias en target/dependency
RUN mvn -B -DskipTests package dependency:copy-dependencies

# Etapa 2: ejecutar solo con el JRE (imagen más pequeña, sin Maven)
FROM eclipse-temurin:17-jre
WORKDIR /app

# Copiamos el jar generado y las dependencias
COPY --from=build /app/target/chat-0.1.0-SNAPSHOT.jar app.jar
COPY --from=build /app/target/dependency ./dependency

# Render indica el puerto en PORT; el código ya lo lee.
# MONGODB_URI se configura como variable de entorno en Render (nunca en la imagen).
CMD ["java", "-cp", "app.jar:dependency/*", "es.udit.chat.ServidorWebSocket"]
