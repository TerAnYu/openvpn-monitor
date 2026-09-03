FROM debian:bookworm-slim

# 1. Установка базовых утилит для добавления репозитория
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    gnupg \
    && rm -rf /var/lib/apt/lists/*

# 2. Добавление официального GPG-ключа и репозитория openvpn-monitor
RUN curl -sS https://repo.openbytes.ie/openbytes.gpg > /usr/share/keyrings/openbytes.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/openbytes.gpg] https://repo.openbytes.ie/openvpn-monitor/debian bookworm main" > /etc/apt/sources.list.d/openvpn-monitor.list

# 3. ХАК: Полная блокировка запуска служб и подмена systemctl во всех возможных путях
RUN echo '#!/bin/sh\nexit 101' > /usr/sbin/policy-rc.d && \
    chmod +x /usr/sbin/policy-rc.d && \
    ln -sf /bin/true /usr/bin/systemctl && \
    ln -sf /bin/true /usr/sbin/systemctl && \
    ln -sf /bin/true /sbin/systemctl && \
    ln -sf /bin/true /bin/systemctl

# 4. Установка пакета и WSGI-сервера (gunicorn) для запуска веб-приложения
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3-openvpn-monitor \
    python3-geoip2 \
    gunicorn \
    && rm -rf /var/lib/apt/lists/*

# Порт для веб-интерфейса
EXPOSE 8080

# Запуск приложения через gunicorn
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "openvpn_monitor.app:application"]
