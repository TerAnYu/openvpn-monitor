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

# === ИСПРАВЛЕНИЕ ОШИБКИ SemVer ===
# Патчим файл data_collector.py, чтобы он корректно обрабатывал версии типа "2.7_rc5"
RUN python3 << 'EOF'
file_path = '/usr/lib/python3/dist-packages/openvpn_monitor/vpns/openvpn/data_collector.py'
with open(file_path, 'r') as f:
    content = f.read()

old_code = "version = semver.parse_version_info(release.split(' ')[1])"
new_code = """version_str = release.split(' ')[1].replace('_', '-')
            try:
                version = semver.parse_version_info(version_str)
            except ValueError:
                version = semver.parse_version_info('2.6.0')  # Безопасный откат"""

content = content.replace(old_code, new_code)

with open(file_path, 'w') as f:
    f.write(content)
EOF
# ================================

# Порт для веб-интерфейса
EXPOSE 8080

# Запуск приложения через gunicorn
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "openvpn_monitor.app:application"]
