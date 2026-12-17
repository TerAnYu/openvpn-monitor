# OpenVPN Monitor Docker

Docker-образ для [openvpn-monitor](https://github.com/furlongm/openvpn-monitor) на базе Python 3.11 + Gunicorn.

## Готовый образ

```bash
docker pull ghcr.io/teranyu/openvpn-monitor:latest
```

## Быстрый старт

### Сборка и запуск

```bash
docker compose up -d
```

Или отдельно:

```bash
docker build -t ghcr.io/teranyu/openvpn-monitor:latest .
docker compose up -d
```

### Конфигурация

Отредактируйте `openvpn-monitor.conf` — добавьте секции для ваших OpenVPN-серверов:

```ini
[openvpn-monitor]
site=My Site
enable_maps=False
geoip_data=/usr/share/GeoIP/GeoLite2-City.mmdb

[myvpn]
host=10.0.0.1
port=7505
name=My VPN
show_disconnect=false
```

### GeoIP база

Поместите файл `GeoLite2-City.mmdb` в корень проекта (скачать с [MaxMind](https://dev.maxmind.com/geoip/geolite2-free-geolocation-data/)).

### Порты

Веб-интерфейс доступен на `http://localhost:8080`.

## Патчи

Dockerfile включает патчи для совместимости с OpenVPN 2.7+:

- Нормализация версий (`2.7_rc5` → `2.7.0-rc5`)
- Обработка timeout при подключении к management-порту
- Префиксы протоколов (`udp4:`, `tcp4:` и т.д.)
- MAC-адреса с суффиксом `@0` (DCO)
- Защита шаблона от `None` last_seen

## Структура

| Файл | Назначение |
|------|-----------|
| `Dockerfile` | Python 3.11-slim + pip install openvpn-monitor + gunicorn + патчи |
| `docker-compose.yml` | Конфиг и GeoIP через volumes, port 8080 |
| `openvpn-monitor.conf` | Конфигурация мониторинга |
| `GeoLite2-City.mmdb` | GeoIP база (не в git, скачивается отдельно) |
