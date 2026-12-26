# Stock Apache Ignite server (as the vendor's takserver-ignite image) plus a client program that is
# configured like TAK Server's cluster mode. Study use only.
FROM eclipse-temurin:17-jdk-jammy
RUN apt-get update \
    && apt-get install -y --no-install-recommends tini unzip curl ca-certificates dnsutils \
    && rm -rf /var/lib/apt/lists/*
ARG IGNITE_VERSION=2.18.0
# SHA-512 of the binary distribution, from https://archive.apache.org/dist/ignite/2.18.0/apache-ignite-2.18.0-bin.zip.sha512
ARG IGNITE_SHA512=f1eba2c899e3aa4a3f50f9db9da1342ce6a0009de8e1fb2c9e751cb84346a764fe2385e2753eac1a90e500ff1a7fd531ea1b0251072ba7b57373b63b829a68bd
RUN curl -fsSLo /tmp/ignite.zip "https://archive.apache.org/dist/ignite/${IGNITE_VERSION}/apache-ignite-${IGNITE_VERSION}-bin.zip" \
    && echo "${IGNITE_SHA512}  /tmp/ignite.zip" | sha512sum -c - \
    && unzip -q /tmp/ignite.zip -d /opt \
    && mv "/opt/apache-ignite-${IGNITE_VERSION}-bin" /opt/ignite \
    && rm /tmp/ignite.zip
ENV IGNITE_HOME=/opt/ignite \
    IGNITE_QUIET=false \
    IGNITE_UPDATE_NOTIFIER=false
COPY server.xml /config/server.xml
COPY Client.java /opt/study/Client.java
COPY entrypoint.sh client.sh /opt/study/
RUN chmod +x /opt/study/entrypoint.sh /opt/study/client.sh
EXPOSE 47100 47500
# tini forwards SIGTERM to the whole process group, so the JVM runs its shutdown hook (a graceful leave)
ENTRYPOINT ["/usr/bin/tini", "-g", "--", "/opt/study/entrypoint.sh"]
