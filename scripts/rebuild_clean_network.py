import json, re, math, urllib.request, time
from pathlib import Path

ROOT = Path('/home/ubuntu/karachisafar')

def hav(a, b):
    R = 6371000.0
    la1, ln1, la2, ln2 = map(math.radians, [a[0], a[1], b[0], b[1]])
    h = math.sin((la2-la1)/2)**2 + math.cos(la1)*math.cos(la2)*math.sin((ln2-ln1)/2)**2
    return 2 * R * math.asin(min(1.0, math.sqrt(h)))

def polyline_len(pts):
    return sum(hav(pts[i-1], pts[i]) for i in range(1, len(pts)))

# 1. Load transitData.ts stops & routes
td_path = ROOT / 'src' / 'data' / 'transitData.ts'
td_txt = td_path.read_text()

stops = {}
for m in re.finditer(
    r"'([^']+)':\s*\{\s*id:\s*'([^']+)',\s*name:\s*'([^']+)',\s*urduName:\s*'([^']*)',\s*lat:\s*([0-9.-]+),\s*lng:\s*([0-9.-]+)",
    td_txt
):
    sid, _, name, urdu, lat, lng = m.groups()
    stops[sid] = {'id': sid, 'name': name, 'urdu': urdu, 'lat': float(lat), 'lng': float(lng)}

routes = {}
for m in re.finditer(r"id:\s*'([^']+)',\s*code:\s*'([^']+)',\s*name:\s*'([^']+)'[\s\S]*?category:\s*'([^']+)'[\s\S]*?stops:\s*\[([\s\S]*?)\]", td_txt):
    rid, code, name, cat, sstr = m.groups()
    routes[rid] = {'id': rid, 'code': code, 'name': name, 'category': cat, 'stops': re.findall(r"'([^']+)'", sstr)}

# Load current roadPolylines.ts (for GREEN-LINE-BRT) and kml_routes_fresh.json (for PBS/EV)
rp_path = ROOT / 'src' / 'data' / 'roadPolylines.ts'
rp_txt = rp_path.read_text()
old_rp = json.loads(re.sub(r',\s*([\]\}])', r'\1', re.search(r'export const ROAD_POLYLINES[^=]*=\s*(\{[\s\S]*?\n\});', rp_txt).group(1)))

with open(ROOT / 'scripts' / 'kml_routes_fresh.json') as f:
    kml_raw = json.load(f)

kml_name_to_id = {
    "R1 (Khokrapar No. 1 to Dockyard)": "R-1",
    "R2 (Power House Chowrangi to Korangi Crossing)": "R-2",
    "R3 (Power House Chowrangi to Nasir Jump)": "R-3",
    "R4 (Power House Chowrangi to Keamari)": "R-4",
    "R8 (Yousuf Goth to Tower)": "R-8",
    "R9 (Al Khidmat Hadeed to Tower)": "R-9",
    "R10 (Numaish to Ibrahim Hyderi)": "R-10",
    "R11 (Miran Nakka to Ziauddin Hospital)": "R-11",
    "R12 (Memon Goth to Lucky Star)": "R-12",
    "R13 (Hawksbay to Tower )": "R-13",
    "EV1 (Malir Cantt to Dolmen Mall Clifton)": "EV-1",
    "EV2 (Bahria Town to Malir Halt)": "EV-2",
    "EV4 (Bahria Town to Ayesha Manzil)": "EV-4",
    "EV3 (Malir Cantt to Numaish)": "EV-3",
    "EV5 (DHA City to Sohrab Goth)": "EV-5",
}
kml_by_id = {rid: [[round(p[0], 6), round(p[1], 6)] for p in kml_raw[kname]] for kname, rid in kml_name_to_id.items()}

# 2. Explicit known accurate stop coordinate fixes (verified via OSM/Nominatim & KML corridors)
STOP_COORD_OVERRIDES = {
    # Shahrah-e-Faisal & Malir Cantt / Bahria / Landhi / Baldia / Clifton fixes
    'laal-kothi': (24.86215, 67.06906),
    'nursery': (24.85990, 67.06280),
    'karsaz': (24.87494, 67.09606),
    'baloch-colony-flyover': (24.86600, 67.08010),
    'paf-base-faisal': (24.88159, 67.11142),
    'drigh-road-station': (24.88769, 67.12584),
    'nata-khan': (24.88684, 67.14078),
    'colony-gate': (24.88714, 67.15331),
    'star-gate': (24.88693, 67.16174),
    'malir-halt': (24.88664, 67.17315),
    'malir-15': (24.87747, 67.19078),
    'dawood-chowrangi': (24.85057, 67.20836),
    'korangi-crossing': (24.82032, 67.10317),
    'nasir-jump': (24.82103, 67.12521),
    'bahria-town-gate': (24.99393, 67.31702),
    'cantt-bazar': (24.93073, 67.20433),
    'cmh-malir': (24.94879, 67.21440),
    'checkpost-2': (24.90944, 67.18393),
    'tank-chowk': (24.91821, 67.18296),
    'model-colony-mor': (24.89752, 67.17980),
    'jinnah-avenue': (24.89254, 67.17803),
    'dolmen-mall-clifton': (24.80360, 67.02837),
    '26th-street': (24.79600, 67.03874),
    'safoora-chowrangi': (24.93687, 67.14366),
    'mausamiyat': (24.93567, 67.13843),
    'darul-sehat': (24.91424, 67.12749),
    'johar-chowrangi': (24.91171, 67.12514),
    'johar-mor': (24.90439, 67.11381),
    'millennium-mall': (24.90077, 67.11510),
    'yousuf-goth': (24.95853, 66.92394),
    'naval-colony': (24.94429, 66.93345),
    'ittehad-town': (24.93266, 66.93989),
    'moach-goth': (24.92589, 66.94443),
    'baldia-town': (24.91188, 66.95440),
    'gulbai': (24.87754, 66.97474),
    'agra-taj': (24.87221, 66.97460),
    'dua-restaurant': (24.86987, 66.97808),
    'ici-flyover': (24.85643, 66.98734),
    'hawksbay': (24.86289, 66.84960),
    'pma': (24.86819, 66.91777),
    'truck-adda': (24.86785, 66.93533),
    'mauripur-road': (24.87076, 66.96740),
    'miran-nakka': (24.87070, 66.97708),
    'bihar-colony': (24.87366, 66.98206),
    'shireen-jinnah': (24.81636, 67.01035),
    'abdullah-shah-ghazi': (24.81360, 67.02710),
    'bilawal-chowrangi': (24.81679, 67.01699),
    'ziauddin-clifton': (24.81710, 67.01536),
    'regent-plaza': (24.85657, 67.04254),
    'fawwara-chowk': (24.85357, 67.02538),
    'saddar-mobile': (24.86013, 67.02555),
    'jama-cloth': (24.85884, 67.01432),
    'light-house': (24.85690, 67.00910),
    'keamari-docks': (24.82110, 66.97600),
    'khokhrapar': (24.90280, 67.20480),
    'memon-goth': (24.91351, 67.24588),
    'quaidabad': (24.85517, 67.21270),
    'manzil-pump': (24.85419, 67.24394),
    'razzakabad': (24.86230, 67.28466),
    'port-qasim-mor': (24.86536, 67.30954),
    'steel-mill-mor': (24.86202, 67.32271),
    'dumba-goth': (24.98541, 67.20934),
    'malir-cantt-gate-5': (24.96275, 67.18572),
    'malir-cantt-gate-6': (24.95038, 67.18308),
    'bahria-precinct-21': (25.04324, 67.32331),
    'bahria-precinct-11a': (25.02983, 67.31899),
    'bahria-hospital': (25.02381, 67.31477),
    'bahria-ali-flyover': (25.01835, 67.30963),
    'maymar-mor': (24.98920, 67.13366),
    'new-sabzi-mandi': (24.97113, 67.11635),
    'jamali-pull': (24.96143, 67.10670),
    'baqai-university': (24.99149, 67.16748),
    'toll-plaza-m9': (24.98916, 67.18355),
    'usmania': (25.00451, 67.35257),
    'qayyumabad': (24.82942, 67.08115),
    'kpt-interchange': (24.83270, 67.07590),
    'iobm': (24.81638, 67.10900),
    'sea-view-clock-tower': (24.80555, 67.03075),
    'akhtar-colony': (24.83740, 67.06709),
    'dha-phase-1': (24.83904, 67.06379),
    'rim-jhim': (24.93910, 67.15685),
    'malir-cantt-cp5': (24.94695, 67.18182),
    'shafiq-mor': (24.96190, 67.07110),
    'sakhi-hassan': (24.95894, 67.06207),
    'five-star': (24.93976, 67.04520),
    'shan-chowrangi': (24.83483, 67.09948),
    'gulshan-chowrangi': (24.92490, 67.09129),
    'cod': (24.88909, 67.12407),
    'shah-faisal-colony': (24.87806, 67.14539),
    'bhains-colony': (24.84380, 67.25620),
    'ned-university': (24.93080, 67.11280),
    'sheikh-zayed': (24.93190, 67.11650),
    'karachi-university': (24.93380, 67.12180),
    'safari-park': (24.92450, 67.10720),
    'urdu-university': (24.92120, 67.10180),
    'akuh': (24.89200, 67.07450),
    'liaquat-national': (24.89070, 67.07500),
    'nihal-hospital': (24.88320, 67.18420),
    'road-2400': (24.99650, 67.06530),
}

for sid, (la, ln) in STOP_COORD_OVERRIDES.items():
    if sid in stops:
        stops[sid]['lat'] = la
        stops[sid]['lng'] = ln

# 3. Fix stop ordering along actual routes where stops were scrambled
ROUTE_STOP_FIXES = {
    'EV-1': [
        'cmh-malir', 'cantt-bazar', 'tank-chowk', 'checkpost-2', 'model-colony-mor', 'jinnah-avenue',
        'star-gate', 'colony-gate', 'nata-khan', 'drigh-road-station', 'paf-base-faisal',
        'karsaz', 'baloch-colony-flyover', 'laal-kothi', 'nursery', 'ftc',
        'kala-pull', 'dha-phase-1', 'akhtar-colony', 'masjid-e-ayesha', 'sea-view-clock-tower', 'dolmen-mall-clifton'
    ],
    'EV-3': [
        'malir-cantt-cp5', 'askari-5', 'rim-jhim', 'safoora-chowrangi', 'mausamiyat',
        'kamran-chowrangi', 'darul-sehat', 'johar-chowrangi', 'johar-mor', 'millennium-mall',
        'dalmia-road', 'national-stadium', 'akuh', 'liaquat-national', 'new-town',
        'jail-chowrangi', 'dawood-eng-uni', 'islamia-college', 'numaish-chowrangi'
    ],
    'R-1': [
        'khokhrapar', 'saudabad', 'rcd-ground', 'kala-board', 'malir-halt',
        'colony-gate', 'nata-khan', 'drigh-road-station', 'paf-base-faisal',
        'karsaz', 'laal-kothi', 'nursery', 'ftc', 'regent-plaza', 'metropole',
        'fawwara-chowk', 'shaheen-complex', 'chundrigar-road', 'merewether-tower',
        'fish-harbour', 'dockyard'
    ],
    'R-2': [
        'power-house', 'up-mor', 'nagan-chowrangi', 'shafiq-mor', 'sohrab-goth',
        'gulshan-chowrangi', 'nipa-chowrangi', 'johar-mor', 'drigh-road-station', 'cod',
        'colony-gate', 'shah-faisal-colony', 'singer-chowrangi', 'indus-hospital', 'khaddi-stop'
    ],
    'R-8': [
        'yousuf-goth', 'naval-colony', 'ittehad-town', 'moach-goth', 'saeedabad', 'baldia-town',
        'sher-shah', 'gulbai', 'agra-taj', 'dua-restaurant', 'ici-flyover', 'jinnah-bridge', 'merewether-tower'
    ],
    'R-9': [
        'gulshan-e-hadeed', 'steel-mill-mor', 'port-qasim-mor', 'razzakabad', 'fast-university',
        'manzil-pump', 'quaidabad', 'malir-15', 'kala-board', 'malir-halt',
        'colony-gate', 'nata-khan', 'drigh-road-station', 'paf-base-faisal',
        'karsaz', 'laal-kothi', 'nursery', 'ftc', 'regent-plaza', 'metropole',
        'fawwara-chowk', 'shaheen-complex', 'chundrigar-road', 'merewether-tower'
    ],
    'G-3': [
        'kiran-hospital', 'safoora-chowrangi', 'mausamiyat', 'karachi-university',
        'sheikh-zayed', 'ned-university', 'safari-park', 'urdu-university',
        'nipa-chowrangi', 'hassan-square', 'new-town', 'jail-chowrangi',
        'dawood-eng-uni', 'islamia-college', 'guru-mandir', 'numaish-chowrangi',
        'capri-cinema', 'jama-cloth', 'light-house', 'merewether-tower'
    ],
    'R-11': [
        'shireen-jinnah', 'ziauddin-clifton', 'bilawal-chowrangi', 'abdullah-shah-ghazi',
        'khadda-market', 'submarine-chowk', 'pidc-chowk', 'us-consulate', 'mt-khan-road',
        'jinnah-bridge', 'agra-taj', 'miran-nakka', 'bihar-colony'
    ],
    'R-12': [
        'memon-goth', 'khokhrapar', 'saudabad', 'rcd-ground', 'kala-board', 'malir-15',
        'quaidabad', 'dawood-chowrangi', 'babar-market', 'korangi-5', 'indus-hospital',
        'nasir-jump', 'korangi-crossing', 'qayyumabad', 'ftc', 'lucky-star'
    ],
    'BURKI-COACH': [
        'surjani-sec-9', 'two-minute-chowrangi', 'power-house', 'nagan-chowrangi',
        'sohrab-goth', 'ayesha-manzil', 'liaquatabad-10', 'guru-mandir', 'numaish-chowrangi',
        'merewether-tower', 'mauripur-road', 'gulbai', 'sher-shah', 'ghani-chowrangi',
        'metroville', 'frontier-mor', 'mominabad', 'saeedabad'
    ],
    'G-11': [
        'orangi-zia-chowk', 'orangi-islam-chowk', 'orangi-5', 'banaras-chowk', 'habib-bank',
        'nazimabad-7', 'liaquatabad-10', 'karimabad', 'water-pump', 'sohrab-goth',
        'nipa-chowrangi', 'safari-park', 'gulshan-block-10', 'rabia-city', 'pehalwan-goth'
    ],
    'R-13': [
        'hawksbay', 'pma', 'truck-adda', 'mauripur-road', 'agra-taj', 'gulbai', 'jinnah-bridge', 'merewether-tower'
    ],
}

for rid, sids in ROUTE_STOP_FIXES.items():
    routes[rid]['stops'] = sids

# 4. Helper functions for OSRM and spur cleanup
def osrm_nearest_major(lat, lng):
    url = f"https://router.project-osrm.org/nearest/v1/driving/{lng},{lat}?number=10"
    req = urllib.request.Request(url, headers={'User-Agent': 'KarachiSafar/2.0'})
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            d = json.loads(r.read())
        wps = d.get('waypoints', [])
        bad_words = ('street', 'lane', 'gali', 'alley', 'circular', 'sector', 'block', 'service')
        good_words = ('road', 'shahrah', 'avenue', 'highway', 'expressway', 'flyover', 'bridge', 'chowrangi', 'boulevard', 'corridor', 'jinnah', 'faisal', 'university', 'minhas', 'taufiq', 'korangi', 'mauripur', 'hub', 'nishtar')
        best = None
        best_score = 1e9
        for wp in wps:
            dist = wp.get('distance', 999)
            if dist > 450: continue
            name = (wp.get('name') or '').lower()
            pen = 0
            if not name: pen += 320
            if any(b in name for b in bad_words): pen += 420
            if any(g in name for g in good_words): pen -= 180
            sc = dist + pen
            if sc < best_score:
                best_score = sc
                lon, la = wp['location']
                best = [round(la, 6), round(lon, 6)]
        if best:
            return best
        if wps:
            lon, la = wps[0]['location']
            return [round(la, 6), round(lon, 6)]
    except Exception as e:
        print('nearest err:', e)
    return [lat, lng]

def osrm_driving_route(waypoints, continue_straight=True):
    coords_str = ';'.join(f"{p[1]},{p[0]}" for p in waypoints)
    cs = 'true' if continue_straight else 'false'
    url = f"https://router.project-osrm.org/route/v1/driving/{coords_str}?overview=full&geometries=geojson&continue_straight={cs}"
    req = urllib.request.Request(url, headers={'User-Agent': 'KarachiSafar/2.0'})
    with urllib.request.urlopen(req, timeout=20) as r:
        d = json.loads(r.read())
    if d.get('code') != 'Ok' or not d.get('routes'):
        return None
    return [[round(p[1], 6), round(p[0], 6)] for p in d['routes'][0]['geometry']['coordinates']]

def dedupe_pts(pts, min_m=1.0):
    if not pts: return pts
    out = [pts[0]]
    for p in pts[1:]:
        if hav(out[-1], p) >= min_m:
            out.append(p)
    return out

def collapse_spurs(pts, stop_coords=None, min_spur=90, max_spur=950, max_back=95, ratio=1.85):
    pts = list(pts)
    removed = 0
    for _ in range(60):
        c = [0.0]
        for i in range(1, len(pts)):
            c.append(c[-1] + hav(pts[i-1], pts[i]))
        n = len(pts)
        found = None
        for i in range(n - 5):
            for j in range(i + 4, n):
                plen = c[j] - c[i]
                if plen > max_spur: break
                if plen < min_spur: continue
                d = hav(pts[i], pts[j])
                if d < max_back and plen > ratio * max(d, 10):
                    # Protect spurs that serve an official stop far from endpoints
                    if stop_coords:
                        serves_stop = False
                        for sc in stop_coords:
                            d_ends = min(hav(sc, pts[i]), hav(sc, pts[j]))
                            if d_ends > 280:
                                d_in = min(hav(sc, pts[k]) for k in range(i+1, j))
                                if d_in < d_ends - 150 and d_in < 350:
                                    serves_stop = True
                                    break
                        if serves_stop:
                            continue
                    found = (i, j)
                    break
            if found: break
        if not found: break
        i, j = found
        pts = pts[:i+1] + pts[j:]
        removed += 1
    return dedupe_pts(pts), removed

def densify_linear(pts, max_seg_m=75):
    out = [pts[0]]
    for i in range(1, len(pts)):
        a, b = out[-1], pts[i]
        d = hav(a, b)
        if d > max_seg_m:
            steps = int(math.ceil(d / max_seg_m))
            for k in range(1, steps):
                t = k / steps
                out.append([round(a[0] + (b[0]-a[0])*t, 6), round(a[1] + (b[1]-a[1])*t, 6)])
        out.append(b)
    return out

def fill_sparse_gaps_osrm(pts, min_gap_m=360):
    out = [pts[0]]
    filled = 0
    for i in range(1, len(pts)):
        a, b = out[-1], pts[i]
        d = hav(a, b)
        if d > min_gap_m:
            try:
                sub = osrm_driving_route([a, b], continue_straight=False)
                time.sleep(0.05)
                if sub and len(sub) >= 2:
                    slen = polyline_len(sub)
                    if slen <= d * 1.28:
                        out.extend(sub[1:])
                        filled += 1
                        continue
            except Exception:
                pass
        out.append(b)
    return dedupe_pts(out), filled

def compute_monotonic_offsets(poly, stop_ids):
    coords = [(stops[sid]['lat'], stops[sid]['lng']) for sid in stop_ids]
    n_stops = len(coords)
    n_verts = len(poly)
    # DP: minimize sum of distances from each stop to chosen vertex v_i with v_0 <= v_1 <= ... <= v_{k-1}
    # Precompute distance matrix (n_stops x n_verts)
    INF = 1e15
    dp = [[INF]*n_verts for _ in range(n_stops)]
    parent = [[0]*n_verts for _ in range(n_stops)]
    for v in range(n_verts):
        dp[0][v] = hav(coords[0], poly[v])
    for s in range(1, n_stops):
        best_prev = INF
        best_idx = 0
        for v in range(n_verts):
            if dp[s-1][v] < best_prev:
                best_prev = dp[s-1][v]
                best_idx = v
            d = hav(coords[s], poly[v])
            dp[s][v] = best_prev + d
            parent[s][v] = best_idx
    # Backtrack from best last vertex
    last_v = min(range(n_verts), key=lambda v: dp[n_stops-1][v])
    offs = [0]*n_stops
    cur = last_v
    for s in range(n_stops-1, -1, -1):
        offs[s] = cur
        if s > 0:
            cur = parent[s][cur]
    return offs

# 5. Process all 33 routes
new_polylines = {}
new_offsets = {}

print("=== REBUILDING GREEN-LINE-BRT ===")
gl = densify_linear(old_rp['GREEN-LINE-BRT'], max_seg_m=70)
# Project road-2400 precisely onto gl
new_polylines['GREEN-LINE-BRT'] = gl
new_offsets['GREEN-LINE-BRT'] = compute_monotonic_offsets(gl, routes['GREEN-LINE-BRT']['stops'])
max_d_gl = max(hav((stops[sid]['lat'], stops[sid]['lng']), gl[off]) for sid, off in zip(routes['GREEN-LINE-BRT']['stops'], new_offsets['GREEN-LINE-BRT']))
print(f"  GREEN-LINE-BRT: verts={len(gl)} max_stop_dist={max_d_gl:.0f}m")

print("\n=== REBUILDING 15 PBS & EV ROUTES ===")
for rid, kpts in kml_by_id.items():
    sids = routes[rid]['stops']
    s_first = (stops[sids[0]]['lat'], stops[sids[0]]['lng'])
    s_last = (stops[sids[-1]]['lat'], stops[sids[-1]]['lng'])
    if hav(s_first, kpts[-1]) + hav(s_last, kpts[0]) < hav(s_first, kpts[0]) + hav(s_last, kpts[-1]):
        kpts = list(reversed(kpts))
        print(f"  {rid}: reversed KML to match stop direction")
    s_coords = [(stops[s]['lat'], stops[s]['lng']) for s in sids]
    pts, rem = collapse_spurs(kpts, stop_coords=s_coords, min_spur=80, max_spur=450, max_back=65, ratio=2.2)
    pts, filled = fill_sparse_gaps_osrm(pts, min_gap_m=360)
    new_polylines[rid] = pts
    offs = compute_monotonic_offsets(pts, routes[rid]['stops'])
    new_offsets[rid] = offs
    max_d = max(hav((stops[sid]['lat'], stops[sid]['lng']), pts[off]) for sid, off in zip(routes[rid]['stops'], offs))
    print(f"  {rid:8s}: verts={len(kpts)}->{len(pts)} spurs={rem} gaps_filled={filled} max_stop_dist={max_d:.0f}m")

print("\n=== REBUILDING 17 LOCAL BUS & COACH ROUTES (OSRM driving ONLY) ===")
# Cache major-road snaps per stop
snap_cache = {}
local_ids = [rid for rid in routes if rid not in new_polylines]
for rid in local_ids:
    sids = routes[rid]['stops']
    wps = []
    LOCAL_WAYPOINT_OVERRIDE = {
        'kala-board': (24.88240, 67.18140),
        'malir-halt': (24.88664, 67.17315),
        'godhra-camp': (24.98200, 67.07150),
        'lucky-star': (24.85580, 67.03940),
        'fleet-club': (24.85150, 67.04350),
    }
    for sid in sids:
        if sid in LOCAL_WAYPOINT_OVERRIDE:
            la, ln = LOCAL_WAYPOINT_OVERRIDE[sid]
            wps.append([la, ln])
            continue
        if sid not in snap_cache:
            snap_cache[sid] = osrm_nearest_major(stops[sid]['lat'], stops[sid]['lng'])
            time.sleep(0.03)
        wps.append(snap_cache[sid])
    pts = osrm_driving_route(wps, continue_straight=True)
    time.sleep(0.08)
    if not pts:
        print(f"  ERROR routing {rid}")
        pts = old_rp[rid]
    s_coords = [(stops[s]['lat'], stops[s]['lng']) for s in sids]
    clean_pts, rem = collapse_spurs(pts, stop_coords=s_coords, min_spur=80, max_spur=950, max_back=95, ratio=1.85)
    clean_pts = densify_linear(clean_pts, max_seg_m=150)
    new_polylines[rid] = clean_pts
    offs = compute_monotonic_offsets(clean_pts, sids)
    new_offsets[rid] = offs
    max_d = max(hav((stops[sid]['lat'], stops[sid]['lng']), clean_pts[off]) for sid, off in zip(sids, offs))
    print(f"  {rid:15s}: raw={len(pts):4d} -> clean={len(clean_pts):4d} spurs={rem:2d} max_stop_dist={max_d:.0f}m")

# 6. Save intermediate verification JSON
out_json = {'stops': stops, 'routes': {rid: routes[rid]['stops'] for rid in routes}, 'polylines': new_polylines, 'offsets': new_offsets}
with open('/tmp/rebuilt_network.json', 'w') as f:
    json.dump(out_json, f)
print("\nSaved /tmp/rebuilt_network.json successfully.")
