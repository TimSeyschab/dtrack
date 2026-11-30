FROM docker.io/library/maven:3.9.11-eclipse-temurin-17@sha256:e4a7ace3dc0d645ed97f8d9ad0b0d3f0b14fa8d150138f27f116d7105a639b82 AS build
WORKDIR /build
COPY pom.xml .
COPY src src
ARG MAVEN_PROFILE=""
RUN if [ -n "$MAVEN_PROFILE" ]; then set -- "-P$MAVEN_PROFILE"; else set --; fi \
    && mvn -B "$@" package dependency:copy-dependencies -DincludeScope=runtime

FROM docker.io/library/amazonlinux:2023.8.20250715.0@sha256:472957840eacc161151bea727e9b7db4ca0c4fc857e870a9218e97f5c46b34e6
RUN dnf install -y --releasever=2023.8.20250715 java-17-amazon-corretto-headless \
    && rpm -q java-17-amazon-corretto-headless \
    && dnf clean all
WORKDIR /app
COPY --from=build /build/target/java-demo-1.0.0.jar /app/demo.jar
COPY --from=build /build/target/dependency/ /app/inventory/
USER 65532:65532
ENTRYPOINT ["java", "-cp", "/app/demo.jar:/app/inventory/commons-lang3-3.19.0.jar", "poc.Demo"]
