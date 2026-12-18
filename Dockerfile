FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        novnc \
        qemu-system-x86 \
        qemu-utils \
        websockify \
    && rm -rf /var/lib/apt/lists/*

COPY entrypoint.sh /entrypoint.sh
COPY index.html /usr/share/novnc/index.html
RUN chmod 0755 /entrypoint.sh

EXPOSE 6080
VOLUME ["/storage"]

ENTRYPOINT ["/entrypoint.sh"]
