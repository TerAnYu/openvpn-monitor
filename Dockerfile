FROM python:3.11-slim-bookworm

RUN pip install --no-cache-dir --break-system-packages \
    openvpn-monitor==2.0.4 \
    gunicorn

# Патч для обработки невалидных версий OpenVPN (например, 2.7_rc5) и timeout
RUN python3 << 'EOF'
import re

file_path = '/usr/local/lib/python3.11/site-packages/openvpn_monitor/vpns/openvpn/data_collector.py'
with open(file_path, 'r') as f:
    content = f.read()

# Заменяем проблемную строку на безопасную версию
old_code = "version = semver.parse_version_info(release.split(' ')[1])"
new_code = """if not release:
                logging.warning(f'Failed to get version for VPN: {vpn.get("name")}')
                vpn['management_connection_successful'] = False
                vpn['error'] = 'Failed to get version'
                connection.disconnect()
                return
            version_str = release.split(' ')[1].replace('_', '-')
            try:
                version = semver.Version.parse(version_str)
            except ValueError:
                logging.warning(f'Invalid version format: {version_str}, using fallback')
                version = semver.Version.parse('2.6.0')"""

if old_code in content:
    content = content.replace(old_code, new_code)
    with open(file_path, 'w') as f:
        f.write(content)
    print("Patch applied successfully")
else:
    print("WARNING: Target code not found, patch may not be needed")
EOF

RUN mkdir -p /etc/openvpn-monitor /usr/share/GeoIP

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD python3 -c "import urllib.request; urllib.request.urlopen('http://localhost:8080/')" || exit 1

CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "openvpn_monitor.app:application"]
