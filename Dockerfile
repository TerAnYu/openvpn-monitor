FROM python:3.11-slim-bookworm

RUN pip install --no-cache-dir --break-system-packages \
    openvpn-monitor==2.0.4 \
    gunicorn

# Патч для openvpn-monitor 2.0.4 (OpenVPN 2.7+ совместимость):
# 1. Нормализация версий (2.7_rc5 → 2.7.0-rc5) и обработка timeout
# 2. Обработка префиксов протоколов (udp4:, tcp4:)
# 3. MAC-адреса с суффиксом @0 в ROUTING_TABLE
# 4. Защита шаблона от None last_seen
RUN python3 << 'PATCHEOF'
import os

dc_path = '/usr/local/lib/python3.11/site-packages/openvpn_monitor/vpns/openvpn/data_collector.py'
tpl_path = '/usr/local/lib/python3.11/site-packages/openvpn_monitor/templates/server_session.html'

with open(dc_path, 'r') as f:
    dc = f.read()
with open(tpl_path, 'r') as f:
    tpl = f.read()

patches = []

# 1. Версии: нормализация + timeout
old1 = "version = semver.parse_version_info(release.split(' ')[1])"
new1 = """if not release:
                logging.warning(f'Failed to get version for VPN: {vpn.get("name")}')
                vpn['management_connection_successful'] = False
                vpn['error'] = 'Failed to get version'
                connection.disconnect()
                return
            version_str = release.split(' ')[1].replace('_', '-')
            parts_v = version_str.split('-', 1)
            ver_parts = parts_v[0].split('.')
            while len(ver_parts) < 3:
                ver_parts.append('0')
            version_str = '.'.join(ver_parts)
            if len(parts_v) > 1:
                version_str += '-' + parts_v[1]
            try:
                version = semver.Version.parse(version_str)
            except ValueError:
                logging.warning(f'Invalid version format: {version_str}, using fallback 2.6.0')
                version = semver.Version.parse('2.6.0')"""
if old1 in dc:
    dc = dc.replace(old1, new1)
    patches.append("version normalization")

# 2. Префиксы протоколов (udp4:, tcp4:)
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
                if protocol:
                    session['protocol'] = protocol
                remote_ip = ip_address(remote)"""
if old2 in dc:
    dc = dc.replace(old2, new2)
    patches.append("protocol prefix parsing")

# 3. Метод parse_remote_address
old3 = "    @staticmethod\n    def is_mac_address(s):"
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
if old3 in dc:
    dc = dc.replace(old3, new3)
    patches.append("parse_remote_address method")

# 4. MAC-адреса с суффиксом @0 (OpenVPN 2.7+ DCO)
old4 = "    def is_mac_address(s):\n        return len(s) == 17 and \\"
new4 = "    def is_mac_address(s):\n        s = s.split('@')[0]\n        return len(s) == 17 and \\"
if old4 in dc:
    dc = dc.replace(old4, new4)
    patches.append("mac@0 suffix")

# Также нужно очистить local_ip от @0 в секции ROUTING_TABLE
old5 = """            if routes_section:
                local_ip = parts[1]"""
new5 = """            if routes_section:
                local_ip = parts[1].split('@')[0]"""
if old5 in dc:
    dc = dc.replace(old5, new5)
    patches.append("routing table @0 strip")

with open(dc_path, 'w') as f:
    f.write(dc)

# 5. Шаблон: защита от None last_seen
old_tpl = "{% set last_seen = session.get('last_seen').strftime(datetime_format) %}"
new_tpl = "{% set last_seen = session.get('last_seen').strftime(datetime_format) if session.get('last_seen') else None %}"
if old_tpl in tpl:
    tpl = tpl.replace(old_tpl, new_tpl)
    patches.append("template last_seen guard")

# 6. Убрать логотип Leaflet (attribution control)
maps_js_path = '/usr/local/lib/python3.11/site-packages/openvpn_monitor/templates/maps.js'
with open(maps_js_path, 'r') as f:
    maps_js = f.read()
old_maps = 'var map = L.map("map_canvas", { fullscreenControl: true, fullscreenControlOptions: { position: "topleft" } });'
new_maps = 'var map = L.map("map_canvas", { fullscreenControl: true, fullscreenControlOptions: { position: "topleft" }, attributionControl: false });'
if old_maps in maps_js:
    maps_js = maps_js.replace(old_maps, new_maps)
    patches.append("leaflet attribution removed")
    with open(maps_js_path, 'w') as f:
        f.write(maps_js)

with open(tpl_path, 'w') as f:
    f.write(tpl)

print(f"Patches applied: {', '.join(patches)}")
PATCHEOF

RUN mkdir -p /etc/openvpn-monitor /usr/share/GeoIP

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD python3 -c "import urllib.request; urllib.request.urlopen('http://localhost:8080/')" || exit 1

CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "2", "openvpn_monitor.app:application"]
