FROM python:3.11-slim-bookworm

RUN pip install --no-cache-dir --break-system-packages \
    openvpn-monitor==2.0.4 \
    gunicorn

# Патч для openvpn-monitor 2.0.4:
# 1. Обработка невалидных версий OpenVPN (2.7_rc5) и timeout
# 2. Обработка префиксов протоколов OpenVPN 2.7+ (udp4:, tcp4: и т.д.)
RUN python3 << 'PATCHEOF'
file_path = '/usr/local/lib/python3.11/site-packages/openvpn_monitor/vpns/openvpn/data_collector.py'
with open(file_path, 'r') as f:
    content = f.read()

patches_applied = []

# Патч 1: Обработка невалидных версий и timeout
old1 = "version = semver.parse_version_info(release.split(' ')[1])"
new1 = """if not release:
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
if old1 in content:
    content = content.replace(old1, new1)
    patches_applied.append("version parsing")

# Патч 2: Замена блока парсинга remote_str (добавление strip протокола)
old2 = """                remote_str = parts.popleft()
                if remote_str.count(':') == 1:
                    remote, port = remote_str.split(':')
                elif '(' in remote_str:
                    remote, port = remote_str.split('(')
                    port = port[:-1]
                else:
                    remote = remote_str
                    port = None
                remote_ip = ip_address(remote)"""
new2 = """                remote_str = parts.popleft()
                remote, port, protocol = self.parse_remote_address(remote_str)
                remote_ip = ip_address(remote)"""
if old2 in content:
    content = content.replace(old2, new2)
    patches_applied.append("remote address parsing")

# Патч 3: Добавление метода parse_remote_address перед is_mac_address
old3 = """    @staticmethod
    def is_mac_address(s):"""
new3 = """    @staticmethod
    def parse_remote_address(remote_str):
        protocol = None
        for prefix in ('udp4:', 'udp6:', 'tcp4:', 'tcp6:'):
            if remote_str.startswith(prefix):
                protocol = prefix[:-1]
                remote_str = remote_str[len(prefix):]
                break
        if remote_str.count(':') == 1:
            remote, port = remote_str.split(':')
        elif '(' in remote_str:
            remote, port = remote_str.split('(')
            port = port[:-1]
        else:
            remote = remote_str
            port = None
        return remote, port, protocol

    @staticmethod
    def is_mac_address(s):"""
if old3 in content:
    content = content.replace(old3, new3)
    patches_applied.append("parse_remote_address method")

with open(file_path, 'w') as f:
    f.write(content)
print(f"Patches applied: {', '.join(patches_applied)}")
PATCHEOF

RUN mkdir -p /etc/openvpn-monitor /usr/share/GeoIP

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD python3 -c "import urllib.request; urllib.request.urlopen('http://localhost:8080/')" || exit 1

CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "openvpn_monitor.app:application"]
