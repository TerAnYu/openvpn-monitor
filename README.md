```markdown
# OpenVPN Monitor Docker (Debian) / Docker-образ OpenVPN Monitor (Debian)

**EN:** A production-ready, lightweight Docker image for [openvpn-monitor](https://github.com/furlongm/openvpn-monitor) using the official Debian Bookworm package and Gunicorn. Includes a custom patch to gracefully handle unreachable OpenVPN servers.
**RU:** Готовый к продакшену легковесный Docker-образ для [openvpn-monitor](https://github.com/furlongm/openvpn-monitor), использующий официальный Debian-пакет (Bookworm) и Gunicorn. Включает кастомный патч для корректной обработки недоступных серверов OpenVPN.

## ✨ Features / Особенности

- 🐳 **Docker-образ на базе Debian Bookworm-slim** — минимальный размер, стабильная база
- ⚙️ **Gunicorn в качестве WSGI-сервера** — 2 воркера, bind на `0.0.0.0:8080`
- 🔧 **Кастомный патч `data_collector.py`** — приложение не падает, если OpenVPN-сервер недоступен (timeout/connection refused), а логирует предупреждение
- 🗺️ **GeoIP из коробки** — включена база `GeoLite2-City.mmdb` для отображения клиентов на карте
- 📁 **Монтирование конфигурации через volume** — легко кастомизировать без пересборки образа

## 📋 Requirements / Требования

- Docker & Docker Compose
- Настроенный OpenVPN-сервер с включённым management-интерфейсом (например, `management 127.0.0.1 5555` в `server.conf`)
- Файл конфигурации `openvpn-monitor.conf`
- (Опционально) Актуальная база GeoLite2 — [скачать с MaxMind](https://dev.maxmind.com/geoip/geolite2-free-geolocation-data)

## 🚀 Quick Start / Быстрый старт

### 1. Клонируйте репозиторий
```bash
git clone https://github.com/TerAnYu/docker-openvpn-monitor.git
cd docker-openvpn-monitor
```

### 2. Настройте `openvpn-monitor.conf`
Отредактируйте секции `[VPN1]`, `[VPN2]` под свои OpenVPN-серверы:
```ini
[openvpn-monitor]
site=My VPN Dashboard
enable_maps=True
maps_height=500
geoip_data=/usr/share/GeoIP/GeoLite2-City.mmdb
datetime_format=%Y/%m/%d %H:%M:%S

[VPN1]
name=Main VPN
host=127.0.0.1
port=5555
password=your_management_password
show_disconnect=True
```

### 3. Запустите контейнер
```bash
docker compose up -d
```

Веб-интерфейс будет доступен по адресу: **http://localhost:8080**

## 📂 Project Structure / Структура проекта

```
docker-openvpn-monitor/
├── Dockerfile              # Образ: Debian + патчи + gunicorn
├── docker-compose.yml      # Оркестрация контейнера
├── openvpn-monitor.conf     # Конфигурация (монтируется как volume)
├── GeoLite2-City.mmdb      # GeoIP базаа данных MaxMind
├── README.md
└── .gitignore
```

## 🛠️ Environment & Configuration / Конфигурация

### docker-compose.yml
```yaml
services:
  openvpn-monitor:
    image: ghcr.io/teranyu/docker-openvpn-monitor:latest
    container_name: openvpn-monitor
    ports:
      - "8080:8080"
    volumes:
      - ./openvpn-monitor.conf:/etc/openvpn-monitor/openvpn-monitor.conf:ro
      - ./GeoLite2-City.mmdb:/usr/share/GeoIP/GeoLite2-City.mmdb:ro
    restart: unless-stopped
```

### Ключевые параметры `openvpn-monitor.conf`

| Параметр | Описание |
|---|---|
| `site` | Заголовок сайта в веб-интерфейсе |
| `enable_maps` | Включить карту с подключёнными клиентами (`True`/`False`) |
| `geoip_data` | Путь к GeoIP-базе внутри контейнера |
| `host` / `port` | Адрес management-интерфейса OpenVPN |
| `password` | Пароль management-интерфейса (если задан в OpenVPN) |
| `show_disconnect` | Показывать кнопку отключения клиентов |

## 🔨 Build from Source / Сборка из исходников

Если хотите собрать образ локально:

```bash
docker build -t docker-openvpn-monitor:local .
```

Затем замените `image:` в `docker-compose.yml` на `docker-openvpn-monitor:local`.

## 🐛 Patch Details / Детали патча

Оригинальный `openvpn-monitor` падает с `AttributeError`, если не может подключиться к management-порту OpenVPN. В `Dockerfile` применён Python-патч к `data_collector.py`, который:

1. Проверяет `release` на `None` перед парсингом версии
2. Логирует warning с именем VPN и причиной сбоя
3. Устанавливает флаг `management_connection_successful = False`
4. Корректно закрывает соединение и продолжает работу с другими серверами
