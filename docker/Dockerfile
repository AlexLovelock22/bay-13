# The Bay 13 server. GitHub builds this from what .github/workflows/server.yml exports.
FROM debian:13-slim
RUN apt-get update && apt-get install -y --no-install-recommends tini && rm -rf /var/lib/apt/lists/*
COPY . /server
RUN chmod 755 /server/bay13-server
# Unraid's own "nobody": it needs no rights to anything
USER 99:100
ENV HOME=/tmp
WORKDIR /server
EXPOSE 8442/udp
# tini passes on being told to stop, which Godot wouldn't hear
ENTRYPOINT ["tini", "--", "/server/bay13-server", "--headless"]
