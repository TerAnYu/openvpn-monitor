FROM debian:bookworm-slim

# 1. Установка базовых утилит
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl gnupg \
    && rm -rf /var/lib/apt/lists/*

# 2. Добавление репозитория openvpn-monitor
RUN curl -sS https://repo.openbytes.ie/openbytes.gpg > /usr/share/keyrings/openbytes.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/openbytes.gpg] https://repo.openbytes.ie/openvpn-monitor/debian bookworm main" > /etc/apt/sources.list.d/openvpn-monitor.list

# 3. ХАК: Блокировка systemctl для корректной установки пакетов в Docker
RUN echo '#!/bin/sh\nexit 101' > /usr/sbin/policy-rc.d && \
    chmod +x /usr/sbin/policy-rc.d && \
    ln -sf /bin/true /usr/bin/systemctl && \
    ln -sf /bin/true /usr/sbin/systemctl && \
    ln -sf /bin/true /sbin/systemctl && \
    ln -sf /bin/true /bin/systemctl

# 4. Переустановка для получения гарантированно чистого исходного файла
RUN apt-get update && apt-get install --reinstall -y --no-install-recommends \
    python3-openvpn-monitor \
    python3-geoip2 \
    gunicorn \
    && rm -rf /var/lib/apt/lists/*

# 5. АБСОЛЮТНО НАДЕЖНЫЙ ПАТЧ (сохраняет оригинальные табы/пробелы)
RUN python3 << 'EOF'
file_path = '/usr/lib/python3/dist-packages/openvpn_monitor/vpns/openvpn/data_collector.py'
with open(file_path, 'r') as f:
    lines = f.readlines()

new_lines = []
for line in lines:
    # Ищем целевую строку, которая вызывает сбой
    if 'version = semver.parse_version_info(release.split' in line:
        # Извлекаем ТОЧНЫЕ пробелы/табы из начала оригинальной строки
        prefix = line[:len(line) - len(line.lstrip())]
        
        # Формируем новый блок с тем же отступом
        new_lines.append(f"{prefix}if not release:\n")
        new_lines.append(f"{prefix}    logging.warning(f'Failed to get version for VPN: {{vpn.get(\"name\")}} (Connection refused/timeout)')\n")
        new_lines.append(f"{prefix}    vpn['management_connection_successful'] = False\n")
        new_lines.append(f"{prefix}    vpn['error'] = 'Connection failed'\n")
        new_lines.append(f"{prefix}    connection.disconnect()\n")
        new_lines.append(f"{prefix}    return\n")
        new_lines.append(f"{prefix}else:\n")
        new_lines.append(f"{prefix}    version_str = release.split(' ')[1].replace('_', '-')\n")
        new_lines.append(f"{prefix}    try:\n")
        new_lines.append(f"{prefix}        version = semver.parse_version_info(version_str)\n")
        new_lines.append(f"{prefix}    except (ValueError, IndexError):\n")
        new_lines.append(f"{prefix}        version = semver.parse_version_info('2.6.0')\n")
    else:
        new_lines.append(line)

with open(file_path, 'w') as f:
    f.writelines(new_lines)
print("Patch applied successfully with preserved indentation")
EOF

EXPOSE 8080
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "openvpn_monitor.app:application"]
