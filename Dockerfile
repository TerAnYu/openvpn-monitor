FROM docker-hub.registry.eltex.loc/library/python:3.11-slim-bookworm

RUN pip install --no-cache-dir --break-system-packages \
    openvpn-monitor==2.0.4 \
    gunicorn

RUN mkdir -p /etc/openvpn-monitor /usr/share/GeoIP

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD python3 -c "import urllib.request; urllib.request.urlopen('http://localhost:8080/')" || exit 1

CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "openvpn_monitor.app:application"]
