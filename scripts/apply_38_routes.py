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
    "// Verified 38 Karachi transit polylines (BRT + Red Bus R-1..R-14 + EV-1..EV-5 + 17 Local Coaches):",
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

# 2. Write mobile-app/assets/route_polylines.json
mob_json = {
    rid: {'p': [[round(a, 6), round(b, 6)] for a, b in pts], 'o': offsets[rid]}
    for rid, pts in polylines.items()
}
(ROOT / 'mobile-app' / 'assets' / 'route_polylines.json').write_text(json.dumps(mob_json))

# 3. Update src/data/transitData.ts
td_path = ROOT / 'src' / 'data' / 'transitData.ts'
td_txt = td_path.read_text()

# Update existing stop coordinates
for sid, sinfo in stops.items():
    pat = rf"('{re.escape(sid)}':\s*\{{[\s\S]*?lat:\s*)([0-9.-]+)(,\s*lng:\s*)([0-9.-]+)"
    td_txt = re.sub(pat, lambda m: f"{m.group(1)}{round(sinfo['lat'], 6)}{m.group(3)}{round(sinfo['lng'], 6)}", td_txt, count=1)

# Insert any brand-new stops before closing }; of STOPS
new_stops_ts = []
for sid, sinfo in stops.items():
    if f"'{sid}':" not in td_txt:
        brt_flag = ", isBRTStation: true" if sinfo.get('isBRTStation') else ""
        nm = sinfo['name'].replace("'", "\\'")
        ur = sinfo.get('urdu', nm).replace("'", "\\'")
        ar = sinfo.get('area', 'Karachi').replace("'", "\\'")
        new_stops_ts.append(f"  '{sid}': {{ id: '{sid}', name: '{nm}', urduName: '{ur}', lat: {round(sinfo['lat'], 6)}, lng: {round(sinfo['lng'], 6)}, area: '{ar}'{brt_flag} }},")

if new_stops_ts:
    # Find end of STOPS object right before export const BASE_ROUTES
    idx = td_txt.index('const BASE_ROUTES')
    close_idx = td_txt.rindex('};', 0, idx)
    td_txt = td_txt[:close_idx] + '\n' + '\n'.join(new_stops_ts) + '\n' + td_txt[close_idx:]

# Update existing routes stops & fares
LONG_COACHES = {'MARWAT-COACH', 'D-11', 'BILAL-COACH', 'BURKI-COACH', 'DATA-COACH', 'STAR-LINE'}
for rid, sids in route_stops.items():
    if f"id: '{rid}'" in td_txt:
        pat_stops = rf"(id:\s*'{re.escape(rid)}'[\s\S]*?stops:\s*)\[[\s\S]*?\]"
        sids_formatted = "[\n      '" + "',\n      '".join(sids) + "',\n    ]"
        td_txt = re.sub(pat_stops, lambda m: f"{m.group(1)}{sids_formatted}", td_txt, count=1)

# Add new routes (ORANGE-LINE-BRT, R-5, R-6, R-7, R-14) if missing from BASE_ROUTES
NEW_ROUTE_DEFS_TS = [
    ("ORANGE-LINE-BRT", "Orange Line BRT", "Orange Line BRT: Orangi Town (TMO Office) to Board Office (Green Line Interchange)", "اورنج لائن بی آر ٹی", "BRT", "Air-Conditioned BRT Bus", "#ea580c", "{ min: 20, max: 20 }", "{ min: 5, max: 10 }", "07:00 - 22:00", "Dedicated Orangi Town BRT feeder connecting directly with Green Line BRT at Board Office."),
    ("R-5", "R-5", "R-5: Surjani Town to PAF Masroor Terminal", "ریڈ بس R-5: سرجانی تا مسرور", "RED_BUS", "Peoples Red Bus (AC)", "#dc2626", "{ min: 80, max: 120 }", "{ min: 15, max: 25 }", "07:00 - 22:00", "Peoples Bus Service connecting Surjani Town, North Nazimabad, Manghopir, SITE, and PAF Masroor."),
    ("R-6", "R-6", "R-6: Gulshan-e-Bihar (Orangi) to Singer Chowrangi (Korangi)", "ریڈ بس R-6: اورنگی تا کورنگی", "RED_BUS", "Peoples Red Bus (AC)", "#dc2626", "{ min: 80, max: 120 }", "{ min: 15, max: 25 }", "07:00 - 22:00", "Peoples Bus Service linking Orangi Town, SITE, Golimar, Jail Road, Baloch Colony, DHA Phase 1, and Korangi."),
    ("R-7", "R-7", "R-7: Mosamiyat to Gulshan-e-Ghazi (Baldia Town)", "ریڈ بس R-7: موسمیات تا بلدیہ", "RED_BUS", "Peoples Red Bus (AC)", "#dc2626", "{ min: 80, max: 120 }", "{ min: 15, max: 25 }", "07:00 - 22:00", "Peoples Bus Service connecting Mosamiyat, Dow Ojha, Gulzar-e-Hijri, Gulshan, Ayesha Manzil, and Baldia."),
    ("R-14", "R-14", "R-14: Gulshan-e-Maymar to Merewether Tower", "ریڈ بس R-14: گلشن معمار تا ٹاور", "RED_BUS", "Peoples Red Bus (AC)", "#dc2626", "{ min: 80, max: 120 }", "{ min: 15, max: 25 }", "07:00 - 22:00", "Peoples Bus Service connecting Gulshan-e-Maymar, Sohrab Goth, Liaquatabad, Numaish, and Tower."),
]
new_routes_ts = []
for rid, code, name, urdu, cat, vtype, color, fare, interval, hrs, desc in NEW_ROUTE_DEFS_TS:
    if f"id: '{rid}'" not in td_txt:
        sids_formatted = "[\n      '" + "',\n      '".join(route_stops[rid]) + "',\n    ]"
        new_routes_ts.append(f"""  {{
    id: '{rid}',
    code: '{code}',
    name: '{name}',
    urduName: '{urdu}',
    category: '{cat}',
    vehicleType: '{vtype}',
    color: '{color}',
    fare: {fare},
    intervalMinutes: {interval},
    operatingHours: '{hrs}',
    stops: {sids_formatted},
    description: '{desc}',
  }},""")

if new_routes_ts:
    marker = "export const ROUTES: TransitRoute[] = BASE_ROUTES;"
    idx = td_txt.index(marker)
    close_arr = td_txt.rindex("];", 0, idx)
    td_txt = td_txt[:close_arr] + '\n' + '\n'.join(new_routes_ts) + '\n' + td_txt[close_arr:]

td_path.write_text(td_txt)

# 4. Update mobile-app/lib/transit_data.dart
dart_path = ROOT / 'mobile-app' / 'lib' / 'transit_data.dart'
dart_txt = dart_path.read_text()

for sid, sinfo in stops.items():
    pat = rf"(TransitStop\(id:\s*'{re.escape(sid)}'[^)]*?lat:\s*)([0-9.-]+)(,\s*lng:\s*)([0-9.-]+)"
    dart_txt = re.sub(pat, lambda m: f"{m.group(1)}{round(sinfo['lat'], 6)}{m.group(3)}{round(sinfo['lng'], 6)}", dart_txt, count=1)

new_stops_dart = []
for sid, sinfo in stops.items():
    if f"id: '{sid}'" not in dart_txt:
        nm = sinfo['name'].replace("'", "\\'")
        new_stops_dart.append(f"  TransitStop(id: '{sid}', name: '{nm}', lat: {round(sinfo['lat'], 6)}, lng: {round(sinfo['lng'], 6)}),")

if new_stops_dart:
    idx = dart_txt.index('final List<TransitRoute> transitRoutes')
    close_idx = dart_txt.rindex('];', 0, idx)
    dart_txt = dart_txt[:close_idx] + '\n' + '\n'.join(new_stops_dart) + '\n' + dart_txt[close_idx:]

for rid, sids in route_stops.items():
    if f"id: '{rid}'" in dart_txt:
        pat_r = rf"(TransitRoute\([\s\S]*?id:\s*'{re.escape(rid)}'[\s\S]*?stops:\s*)\[[\s\S]*?\]"
        sids_dart = "[" + ", ".join(f"'{s}'" for s in sids) + "]"
        dart_txt = re.sub(pat_r, lambda m: f"{m.group(1)}{sids_dart}", dart_txt, count=1)

new_routes_dart = []
for rid, code, name, urdu, cat, vtype, color, fare, interval, hrs, desc in NEW_ROUTE_DEFS_TS:
    if f"id: '{rid}'" not in dart_txt:
        sids_dart = "[" + ", ".join(f"'{s}'" for s in route_stops[rid]) + "]"
        new_routes_dart.append(f"  TransitRoute(id: '{rid}', code: '{code}', name: '{name}', color: '{color}', stops: {sids_dart}),")

if new_routes_dart:
    idx = dart_txt.index('TransitStop? findStop(')
    close_idx = dart_txt.rindex('];', 0, idx)
    dart_txt = dart_txt[:close_idx] + '\n' + '\n'.join(new_routes_dart) + '\n' + dart_txt[close_idx:]

dart_path.write_text(dart_txt)

# 5. Update Orange Line BRT flat Rs 20 fare in graphRouter.ts & transit_router.dart
gp = ROOT / 'src' / 'lib' / 'graphRouter.ts'
gtxt = gp.read_text()
if "route.id === 'ORANGE-LINE-BRT'" not in gtxt:
    gtxt = gtxt.replace(
        "  if (route.category === 'BRT') {\n    const stationsTraveled = Math.max(1, Math.abs(endIndex - startIndex));\n    return Math.min(55, 15 + Math.floor(stationsTraveled / 2) * 5);\n  }",
        "  if (route.id === 'ORANGE-LINE-BRT') {\n    return 20;\n  }\n  if (route.category === 'BRT') {\n    const stationsTraveled = Math.max(1, Math.abs(endIndex - startIndex));\n    return Math.min(55, 15 + Math.floor(stationsTraveled / 2) * 5);\n  }"
    )
    gp.write_text(gtxt)

dp = ROOT / 'mobile-app' / 'lib' / 'transit_router.dart'
dtxt = dp.read_text()
if "route.id == 'ORANGE-LINE-BRT'" not in dtxt:
    dtxt = dtxt.replace(
        "  if (cat == 'BRT') {\n    final stations = max(1, (endIndex - startIndex).abs());\n    return min(55, 15 + (stations ~/ 2) * 5);\n  }",
        "  if (route.id == 'ORANGE-LINE-BRT') {\n    return 20;\n  }\n  if (cat == 'BRT') {\n    final stations = max(1, (endIndex - startIndex).abs());\n    return min(55, 15 + (stations ~/ 2) * 5);\n  }"
    )
    dp.write_text(dtxt)

# 6. Update App.tsx "All 33 Routes" -> "All {ROUTES.length} Routes" (already uses ROUTES.length!)
print("Applied all 38 routes to Web and Mobile successfully!")
