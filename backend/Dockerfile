FROM maven:3.9.13-eclipse-temurin-21 AS build
WORKDIR /build
COPY .mvn/docker-settings.xml maven-settings.xml
COPY pom.xml ./
RUN mvn -B -ntp --settings maven-settings.xml dependency:go-offline
COPY src src
RUN mvn -B -ntp --settings maven-settings.xml package -DskipTests

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /build/target/korean-learning-backend-0.1.0-SNAPSHOT.jar app.jar
USER 10001:1000
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
