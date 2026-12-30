# The Bay 13 server. GitHub builds this from what .github/workflows/server.yml exports.
FROM debian:13-slim
RUN apt-get update && apt-get install -y --no-install-recommends tini && rm -rf /var/lib/apt/lists/*
COPY . /server
# Godot doesn't hear that it's to stop, so this leaves it a file to find. Then it has a few seconds to end every match and pay for them (_stop in
# net/server.gd)
COPY --chmod=755 <<'EOF' /server/run.sh
#!/bin/sh
export BAY13_STOP=/tmp/stop
rm -f "$BAY13_STOP"
/server/bay13-server --headless "$@" &
game=$!
trap 'touch "$BAY13_STOP"' TERM INT
while :; do
	wait "$game"
	code=$?
	kill -0 "$game" 2>/dev/null || exit "$code"
done
EOF
RUN chmod 755 /server/bay13-server
# Unraid's own "nobody": it needs no rights to anything
USER 99:100
ENV HOME=/tmp
WORKDIR /server
EXPOSE 8442/udp
ENTRYPOINT ["tini", "--", "/server/run.sh"]
