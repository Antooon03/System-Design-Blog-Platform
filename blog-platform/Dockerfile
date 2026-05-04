# Multi-Stage Build für ARM-kompatibles Image

# Build Stage
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /app

# Kopiere pom.xml und lade Dependencies (für besseres Caching)
COPY pom.xml .
RUN mvn dependency:go-offline -B

# Kopiere Source Code und baue die Anwendung
COPY src ./src
RUN mvn clean package -DskipTests

# Runtime Stage
FROM eclipse-temurin:17-jre
WORKDIR /app

# Erstelle non-root User
RUN addgroup -S spring && adduser -S spring -G spring
USER spring:spring

# Kopiere JAR aus Build Stage
COPY --from=build /app/target/*.jar app.jar

# Expose Port
EXPOSE 8080

# Health Check
HEALTHCHECK --interval=30s --timeout=3s --start-period=40s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:8080/articles/ || exit 1

# Starte Anwendung
ENTRYPOINT ["java", "-jar", "app.jar"]
