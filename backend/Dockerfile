FROM eclipse-temurin:21-jdk AS build
WORKDIR /build
COPY .mvn .mvn
COPY mvnw pom.xml ./
RUN ./mvnw -B -ntp dependency:go-offline
COPY src src
RUN ./mvnw -B -ntp package -DskipTests

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /build/target/korean-learning-backend-0.1.0-SNAPSHOT.jar app.jar
USER 10001:1000
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
