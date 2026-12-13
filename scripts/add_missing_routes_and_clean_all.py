import json, re, math, urllib.request, time
from pathlib import Path

ROOT = Path('/home/ubuntu/karachisafar')

def hav(a, b):
    R = 6371000.0
    la1, ln1, la2, ln2 = map(math.radians, [a[0], a[1], b[0], b[1]])
    h = math.sin((la2-la1)/2)**2 + math.cos(la1)*math.cos(la2)*math.sin((ln2-ln1)/2)**2
    return 2 * R * math.asin(min(1.0, math.sqrt(h)))

def is_small_road(name: str) -> bool:
    n = (name or '').strip().lower()
    if not n:
        return True
    bad = ('street', 'lane', 'gali', 'alley', 'sector', 'block', 'service', 'circular', 'plot')
    return any(b in n for b in bad)

def osrm_major_candidates(lat, lng, limit=5):
    url = f"https://router.project-osrm.org/nearest/v1/driving/{lng},{lat}?number=12"
    req = urllib.request.Request(url, headers={'User-Agent': 'KarachiSafar/2.0'})
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            d = json.loads(r.read())
        wps = d.get('waypoints', [])
        major = []
        fallback = []
        seen = set()
        for wp in wps:
            dist = wp.get('distance', 9999)
            if dist > 900:
                continue
            lon, la = wp['location']
            key = (round(la, 4), round(lon, 4))
            if key in seen:
                continue
            seen.add(key)
            nm = wp.get('name', '')
            if not is_small_road(nm):
                major.append([round(la, 6), round(lon, 6), nm, dist])
            else:
                fallback.append([round(la, 6), round(lon, 6), nm, dist])
        res = major[:limit] if major else fallback[:limit]
        if res:
            return res
    except Exception:
        pass
    return [[lat, lng, '', 0]]

def osrm_route_leg_clean(cands_a, cands_b):
    best = None
    best_score = 1e15
    for a in cands_a[:3]:
        for b in cands_b[:3]:
            url = f"https://router.project-osrm.org/route/v1/driving/{a[1]},{a[0]};{b[1]},{b[0]}?overview=full&geometries=geojson&steps=true&continue_straight=true"
            req = urllib.request.Request(url, headers={'User-Agent': 'KarachiSafar/2.0'})
            try:
                with urllib.request.urlopen(req, timeout=12) as r:
                    d = json.loads(r.read())
                if d.get('code') != 'Ok' or not d.get('routes'):
                    continue
                rt = d['routes'][0]
                dist = rt['distance']
                small_steps = 0
                for st in rt['legs'][0]['steps']:
                    if st.get('maneuver', {}).get('type') == 'arrive':
                        continue
                    if is_small_road(st.get('name', '')) and st.get('distance', 0) > 45:
                        small_steps += 1
                coords = [[round(p[1], 6), round(p[0], 6)] for p in rt['geometry']['coordinates']]
                score = dist + small_steps * 4000
                if score < best_score:
                    best_score = score
                    best = (coords, small_steps, dist)
                if small_steps == 0 and dist < max(400, hav(a[:2], b[:2]) * 1.38):
                    return best
            except Exception:
                continue
            time.sleep(0.03)
    return best

def dedupe_pts(pts, min_m=1.0):
    if not pts: return pts
    out = [pts[0]]
    for p in pts[1:]:
        if hav(out[-1], p) >= min_m:
            out.append(p)
    return out

def collapse_spurs(pts, stop_coords=None, min_spur=80, max_spur=950, max_back=95, ratio=1.85):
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

def densify_linear(pts, max_seg_m=120):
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

def compute_monotonic_offsets(poly, stop_ids, stops):
    coords = [(stops[sid]['lat'], stops[sid]['lng']) for sid in stop_ids]
    n_stops, n_verts = len(coords), len(poly)
    INF = 1e15
    dp = [[INF]*n_verts for _ in range(n_stops)]
    parent = [[0]*n_verts for _ in range(n_stops)]
    for v in range(n_verts):
        dp[0][v] = hav(coords[0], poly[v])
    for s in range(1, n_stops):
        best_prev, best_idx = INF, 0
        for v in range(n_verts):
            if dp[s-1][v] < best_prev:
                best_prev, best_idx = dp[s-1][v], v
            dp[s][v] = best_prev + hav(coords[s], poly[v])
            parent[s][v] = best_idx
    last_v = min(range(n_verts), key=lambda v: dp[n_stops-1][v])
    offs = [0]*n_stops
    cur = last_v
    for s in range(n_stops-1, -1, -1):
        offs[s] = cur
        if s > 0: cur = parent[s][cur]
    return offs

with open('/tmp/rebuilt_network.json') as f:
    net = json.load(f)

stops = net['stops']
route_stops = net['routes']
polylines = net['polylines']
offsets = net['offsets']

# Add new stops for Orange Line BRT, R-5, R-6, R-7, R-14 & fix off-highway local stops
NEW_OR_UPDATED_STOPS = {
    'orange-tmo-office': {'id': 'orange-tmo-office', 'name': 'TMO Office (Orangi Town)', 'urdu': 'ٹی ایم او آفس اورنگی', 'lat': 24.94898, 'lng': 67.00249, 'area': 'Orangi Town', 'isBRTStation': True},
    'orange-pone-panch': {'id': 'orange-pone-panch', 'name': 'Pone Panch Chowrangi (Orangi)', 'urdu': 'پونے پانچ چورنگی', 'lat': 24.93784, 'lng': 67.00599, 'area': 'Orangi Town', 'isBRTStation': True},
    'orange-jinnah-uni': {'id': 'orange-jinnah-uni', 'name': 'Jinnah University for Women (5-C)', 'urdu': 'جناح یونیورسٹی برائے خواتین', 'lat': 24.92690, 'lng': 67.02280, 'area': 'Nazimabad 5-C', 'isBRTStation': True},
    'masroor-terminal': {'id': 'masroor-terminal', 'name': 'PAF Base Masroor Terminal', 'urdu': 'مسرور بیس ٹرمینل', 'lat': 24.89250, 'lng': 66.93900, 'area': 'Mauripur / Masroor'},
    'manghopir': {'id': 'manghopir', 'name': 'Manghopir Road / Sultanabad', 'urdu': 'منگھوپیر روڈ', 'lat': 24.92550, 'lng': 67.01550, 'area': 'SITE / Manghopir'},
    'gulshan-e-bihar': {'id': 'gulshan-e-bihar', 'name': 'Gulshan-e-Bihar (Orangi)', 'urdu': 'گلشن بہار اورنگی', 'lat': 24.97200, 'lng': 66.97400, 'area': 'Orangi Town'},
    'mehmoodabad': {'id': 'mehmoodabad', 'name': 'Mehmoodabad Gate', 'urdu': 'محمود آباد', 'lat': 24.85350, 'lng': 67.07250, 'area': 'Mehmoodabad'},
    'manzoor-colony': {'id': 'manzoor-colony', 'name': 'Manzoor Colony (Korangi Rd)', 'urdu': 'منظور کالونی', 'lat': 24.84750, 'lng': 67.07600, 'area': 'Manzoor Colony'},
    'bilal-chowrangi': {'id': 'bilal-chowrangi', 'name': 'Bilal Chowrangi (Korangi)', 'urdu': 'بلال چورنگی', 'lat': 24.83980, 'lng': 67.14350, 'area': 'Korangi Industrial'},
    'dow-ojha': {'id': 'dow-ojha', 'name': 'Dow University (Ojha Campus)', 'urdu': 'ڈاؤ یونیورسٹی اوجھا', 'lat': 24.94850, 'lng': 67.14450, 'area': 'Gulzar-e-Hijri'},
    'suparco': {'id': 'suparco', 'name': 'SUPARCO (University Link)', 'urdu': 'سپارکو', 'lat': 24.95600, 'lng': 67.13650, 'area': 'Gulzar-e-Hijri'},
    'gulzar-e-hijri': {'id': 'gulzar-e-hijri', 'name': 'Gulzar-e-Hijri (Scheme 33)', 'urdu': 'گلزار ہجری', 'lat': 24.95200, 'lng': 67.11900, 'area': 'Scheme 33'},
    'gulshan-e-ghazi': {'id': 'gulshan-e-ghazi', 'name': 'Gulshan-e-Ghazi (Baldia)', 'urdu': 'گلشن غازی بلدیہ', 'lat': 24.93800, 'lng': 66.95600, 'area': 'Baldia Town'},
    'kati-pahari': {'id': 'kati-pahari', 'name': 'Kati Pahari', 'urdu': 'کٹی پہاڑی', 'lat': 24.94150, 'lng': 67.01950, 'area': 'North Nazimabad'},
    'maymar-extension': {'id': 'maymar-extension', 'name': 'Gulshan-e-Maymar', 'urdu': 'گلشن معمار', 'lat': 25.00800, 'lng': 67.12900, 'area': 'Gulshan-e-Maymar'},
    'ahsanabad': {'id': 'ahsanabad', 'name': 'Ahsanabad (M-9 Link)', 'urdu': 'احسن آباد', 'lat': 24.97800, 'lng': 67.12300, 'area': 'Ahsanabad'},
    'sindh-high-court': {'id': 'sindh-high-court', 'name': 'Sindh High Court / Arts Council', 'urdu': 'سندھ ہائی کورٹ', 'lat': 24.85350, 'lng': 67.02250, 'area': 'Saddar'},
    # Fix off-highway local stops
    'bhains-colony': {'id': 'bhains-colony', 'name': 'Bhains Colony (Labour Square / PMTF)', 'urdu': 'بھینس کالونی', 'lat': 24.84350, 'lng': 67.25600, 'area': 'Landhi / Bhains Colony'},
    'sessi-hospital': {'id': 'sessi-hospital', 'name': 'SESSI Hospital (Mehran Highway)', 'urdu': 'سیسی ہسپتال', 'lat': 24.83387, 'lng': 67.22571, 'area': 'Landhi'},
    'landhi-industrial': {'id': 'landhi-industrial', 'name': 'Landhi Industrial Area (National Hwy)', 'urdu': 'لانڈھی انڈسٹریل', 'lat': 24.85100, 'lng': 67.22100, 'area': 'Landhi'},
    'gora-qabristan': {'id': 'gora-qabristan', 'name': 'Gora Qabristan (Shahrah-e-Faisal)', 'urdu': 'گورا قبرستان', 'lat': 24.85521, 'lng': 67.05035, 'area': 'Shahrah-e-Faisal'},
    'empress-market': {'id': 'empress-market', 'name': 'Empress Market (Saddar)', 'urdu': 'ایمپریس مارکیٹ', 'lat': 24.86210, 'lng': 67.02949, 'area': 'Saddar'},
    'capri-cinema': {'id': 'capri-cinema', 'name': 'Capri Cinema (M.A. Jinnah Rd)', 'urdu': 'کیپری سینما', 'lat': 24.86821, 'lng': 67.02890, 'area': 'Saddar'},
    'moti-mahal': {'id': 'moti-mahal', 'name': 'Moti Mahal (Rashid Minhas Rd)', 'urdu': 'موتی محل', 'lat': 24.92673, 'lng': 67.08918, 'area': 'Gulshan-e-Iqbal'},
}

for sid, sdata in NEW_OR_UPDATED_STOPS.items():
    stops[sid] = sdata

# Define new routes & clean MARWAT-COACH stop list (pure National Highway -> Shahrah-e-Faisal -> Saddar -> Tower -> Keamari)
route_stops['MARWAT-COACH'] = [
    'bhains-colony', 'sessi-hospital', 'dawood-chowrangi', 'quaidabad', 'malir-15',
    'malir-halt', 'colony-gate', 'drigh-road-station', 'paf-base-faisal', 'karsaz',
    'nursery', 'gora-qabristan', 'lucky-star', 'empress-market', 'capri-cinema',
    'jama-cloth', 'merewether-tower', 'keamari-docks'
]
route_stops['ORANGE-LINE-BRT'] = [
    'orange-tmo-office', 'orange-pone-panch', 'orange-jinnah-uni', 'board-office'
]
route_stops['R-5'] = [
    'surjani-sec-7', '4k-chowrangi', 'up-mor', 'shafiq-mor', 'ziauddin-chowrangi',
    'kda-hyderi', 'board-office', 'manghopir', 'valika-mills', 'gulbai', 'masroor-terminal'
]
route_stops['R-6'] = [
    'gulshan-e-bihar', 'orangi-5', 'banaras-chowk', 'paposh-nagar', 'valika-mills',
    'golimar-chowrangi', 'garden-makki', 'new-town', 'jail-chowrangi', 'nursery',
    'baloch-colony-flyover', 'mehmoodabad', 'manzoor-colony', 'dha-phase-1',
    'shan-chowrangi', 'bilal-chowrangi', 'singer-chowrangi'
]
route_stops['R-7'] = [
    'mausamiyat', 'dow-ojha', 'suparco', 'gulzar-e-hijri', 'isphahani-road',
    'gulshan-chowrangi', 'water-pump', 'ayesha-manzil', 'kati-pahari',
    'orangi-5', 'gulshan-e-ghazi'
]
route_stops['R-14'] = [
    'maymar-extension', 'maymar-mor', 'ahsanabad', 'jamali-pull', 'al-asif-square',
    'sohrab-goth', 'ayesha-manzil', 'karimabad', 'liaquatabad-10', 'teen-hatti',
    'jehangir-road', 'guru-mandir', 'numaish-chowrangi', 'taj-complex',
    'sindh-high-court', 'merewether-tower'
]

# Re-route ALL non-KML routes (17 local + ORANGE-LINE-BRT + R-5,6,7,14) strictly on major roads!
PBS_KML_IDS = {'R-1','R-2','R-3','R-4','R-8','R-9','R-10','R-11','R-12','R-13','EV-1','EV-2','EV-3','EV-4','EV-5','GREEN-LINE-BRT'}
target_ids = [rid for rid in route_stops if rid not in PBS_KML_IDS]

cands_cache = {}
for rid in target_ids:
    sids = route_stops[rid]
    for sid in sids:
        if sid not in cands_cache:
            cands_cache[sid] = osrm_major_candidates(stops[sid]['lat'], stops[sid]['lng'])
            time.sleep(0.03)

    full_pts = []
    total_small = 0
    for i in range(len(sids) - 1):
        res = osrm_route_leg_clean(cands_cache[sids[i]], cands_cache[sids[i+1]])
        if res:
            coords, sm, _ = res
            total_small += sm
            if full_pts:
                full_pts.extend(coords[1:])
            else:
                full_pts.extend(coords)
        else:
            full_pts.append([stops[sids[i]]['lat'], stops[sids[i]]['lng']])
            full_pts.append([stops[sids[i+1]]['lat'], stops[sids[i+1]]['lng']])

    s_coords = [(stops[s]['lat'], stops[s]['lng']) for s in sids]
    clean_pts, rem = collapse_spurs(dedupe_pts(full_pts), stop_coords=s_coords)
    clean_pts = densify_linear(clean_pts, max_seg_m=120)
    polylines[rid] = clean_pts
    offs = compute_monotonic_offsets(clean_pts, sids, stops)
    offsets[rid] = offs
    max_d = max(hav((stops[sid]['lat'], stops[sid]['lng']), clean_pts[off]) for sid, off in zip(sids, offs))
    print(f"  {rid:16s}: verts={len(clean_pts):4d} small_steps={total_small:2d} spurs_rem={rem:2d} max_stop_dist={max_d:4.0f}m")

out = {'stops': stops, 'routes': route_stops, 'polylines': polylines, 'offsets': offsets}
with open('/tmp/rebuilt_network.json', 'w') as f:
    json.dump(out, f)
print("Saved /tmp/rebuilt_network.json (38 routes)")
