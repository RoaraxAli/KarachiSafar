import json, re
from pathlib import Path

ROOT = Path('/home/ubuntu/karachisafar')
with open('/tmp/rebuilt_network.json') as f:
    net = json.load(f)

stops = net['stops']
route_stops = net['routes']
polylines = net['polylines']
offsets = net['offsets']

# 1. Write src/data/roadPolylines.ts
lines = [
    "// Clean verified route polylines:",
    "// - Green Line BRT: OSM busway centerline (densified)",
    "// - PBS Red Bus (R-1..R-13) & EV (EV-1..EV-5): Official Google My Maps KML with highway curves smoothed",
    "// - Local Coaches/Minibuses: OSRM driving on main arterial roads with U-turn/gali spurs collapsed",
    "export const ROAD_POLYLINES: Record<string, [number, number][]> = {"
]
for rid, pts in polylines.items():
    lines.append(f'  "{rid}": [')
    for a, b in pts:
        lines.append(f'    [{round(a, 6)}, {round(b, 6)}],')
    lines.append('  ],')
lines.append('};')
lines.append('')
lines.append('export const ROUTE_STOP_OFFSETS: Record<string, number[]> = {')
for rid, offs in offsets.items():
    lines.append(f'  "{rid}": [{", ".join(str(x) for x in offs)}],')
lines.append('};')
(ROOT / 'src' / 'data' / 'roadPolylines.ts').write_text('\n'.join(lines) + '\n')
print("Wrote src/data/roadPolylines.ts")

# 2. Export mobile-app/assets/route_polylines.json
mob_json = {}
for rid, pts in polylines.items():
    mob_json[rid] = {
        'p': [[round(a, 6), round(b, 6)] for a, b in pts],
        'o': offsets[rid],
    }
(ROOT / 'mobile-app' / 'assets' / 'route_polylines.json').write_text(json.dumps(mob_json))
print("Wrote mobile-app/assets/route_polylines.json")

# 3. Update src/data/transitData.ts (stop lat/lng, route stop lists, and accurate 2025/2026 fares)
td_path = ROOT / 'src' / 'data' / 'transitData.ts'
td_txt = td_path.read_text()

for sid, sinfo in stops.items():
    pat = rf"('{re.escape(sid)}':\s*\{{[\s\S]*?lat:\s*)([0-9.-]+)(,\s*lng:\s*)([0-9.-]+)"
    td_txt = re.sub(pat, lambda m: f"{m.group(1)}{round(sinfo['lat'], 6)}{m.group(3)}{round(sinfo['lng'], 6)}", td_txt, count=1)

# Update route stops arrays & fares
LONG_COACHES = {'MARWAT-COACH', 'D-11', 'BILAL-COACH', 'BURKI-COACH', 'DATA-COACH', 'STAR-LINE'}
for rid, sids in route_stops.items():
    # Update stops array for this route id
    pat_stops = rf"(id:\s*'{re.escape(rid)}'[\s\S]*?stops:\s*)\[[\s\S]*?\]"
    sids_formatted = "[\n      '" + "',\n      '".join(sids) + "',\n    ]"
    td_txt = re.sub(pat_stops, lambda m: f"{m.group(1)}{sids_formatted}", td_txt, count=1)

    # Update fare for this route id
    if rid == 'GREEN-LINE-BRT':
        new_fare = '{ min: 15, max: 55 }'
    elif rid.startswith('R-') or rid.startswith('EV-'):
        new_fare = '{ min: 80, max: 120 }'
    elif rid in LONG_COACHES:
        new_fare = '{ min: 40, max: 100 }'
    else:
        new_fare = '{ min: 40, max: 80 }'
    pat_fare = rf"(id:\s*'{re.escape(rid)}'[\s\S]*?fare:\s*)(\{{[^\}}]+\}}|\d+)"
    td_txt = re.sub(pat_fare, lambda m: f"{m.group(1)}{new_fare}", td_txt, count=1)

td_path.write_text(td_txt)
print("Updated src/data/transitData.ts")

# 4. Update mobile-app/lib/transit_data.dart (stop lat/lng + route stops lists)
dart_path = ROOT / 'mobile-app' / 'lib' / 'transit_data.dart'
dart_txt = dart_path.read_text()

for sid, sinfo in stops.items():
    pat = rf"(TransitStop\(id:\s*'{re.escape(sid)}'[^)]*?lat:\s*)([0-9.-]+)(,\s*lng:\s*)([0-9.-]+)"
    dart_txt = re.sub(pat, lambda m: f"{m.group(1)}{round(sinfo['lat'], 6)}{m.group(3)}{round(sinfo['lng'], 6)}", dart_txt, count=1)

for rid, sids in route_stops.items():
    pat_r = rf"(TransitRoute\([\s\S]*?id:\s*'{re.escape(rid)}'[\s\S]*?stops:\s*)\[[\s\S]*?\]"
    sids_dart = "[" + ", ".join(f"'{s}'" for s in sids) + "]"
    dart_txt = re.sub(pat_r, lambda m: f"{m.group(1)}{sids_dart}", dart_txt, count=1)

dart_path.write_text(dart_txt)
print("Updated mobile-app/lib/transit_data.dart")
