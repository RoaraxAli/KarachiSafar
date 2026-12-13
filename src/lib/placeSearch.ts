import { STOPS } from '../data/transitData';
import { calculateDistanceMeters } from './graphRouter';

export interface KarachiPlaceResult {
  id: string;
  stopId?: string;
  name: string;
  subtitle: string;
  category: 'transit' | 'hospital' | 'fast_food' | 'fuel' | 'school' | 'mall' | 'area' | 'place';
  lat: number;
  lng: number;
  distanceMeters?: number;
}

const CURATED_POIS: Omit<KarachiPlaceResult, 'distanceMeters'>[] = [
  // Hospitals
  { id: 'poi-akuh', name: 'Aga Khan University Hospital (AKUH)', subtitle: 'Stadium Road, Karachi', category: 'hospital', lat: 24.8920, lng: 67.0745 },
  { id: 'poi-lnh', name: 'Liaquat National Hospital', subtitle: 'Stadium Road, Karachi', category: 'hospital', lat: 24.8907, lng: 67.0750 },
  { id: 'poi-indus', name: 'The Indus Hospital', subtitle: 'Korangi Crossing, Karachi', category: 'hospital', lat: 24.8222, lng: 67.1337 },
  { id: 'poi-jpmc', name: 'Jinnah Postgraduate Medical Centre (JPMC)', subtitle: 'Rafiqui Shaheed Road, Cantt', category: 'hospital', lat: 24.8520, lng: 67.0439 },
  { id: 'poi-civil', name: 'Dr. Ruth K.M. Pfau Civil Hospital', subtitle: 'Baba-e-Urdu Road, Saddar', category: 'hospital', lat: 24.8576, lng: 67.0116 },
  { id: 'poi-zia-clifton', name: 'Ziauddin Hospital Clifton', subtitle: 'Block 6, Clifton', category: 'hospital', lat: 24.8171, lng: 67.0154 },
  { id: 'poi-zia-nn', name: 'Ziauddin Hospital North Nazimabad', subtitle: 'Block B, North Nazimabad', category: 'hospital', lat: 24.9380, lng: 67.0410 },
  { id: 'poi-south-city', name: 'South City Hospital', subtitle: 'Shahrah-e-Firdousi, Clifton', category: 'hospital', lat: 24.8143, lng: 67.0247 },
  { id: 'poi-tabba', name: 'Tabba Heart Institute', subtitle: 'Federal B Area Block 2', category: 'hospital', lat: 24.9182, lng: 67.0543 },
  { id: 'poi-patel', name: 'Patel Hospital', subtitle: 'Gulshan-e-Iqbal Block 4', category: 'hospital', lat: 24.9228, lng: 67.0937 },
  { id: 'poi-darul-sehat', name: 'Darul Sehat Hospital', subtitle: 'Gulistan-e-Jauhar Block 15', category: 'hospital', lat: 24.9142, lng: 67.1275 },
  { id: 'poi-saifee', name: 'Saifee Hospital', subtitle: 'North Nazimabad Block F', category: 'hospital', lat: 24.9371, lng: 67.0442 },
  // Fast Food / KFC
  { id: 'poi-kfc-boat', name: 'KFC Boat Basin', subtitle: 'Block 5, Clifton', category: 'fast_food', lat: 24.8234, lng: 67.0312 },
  { id: 'poi-kfc-26', name: 'KFC 26th Street', subtitle: 'Badar Commercial, DHA Phase 5', category: 'fast_food', lat: 24.8012, lng: 67.0425 },
  { id: 'poi-kfc-bahadurabad', name: 'KFC Bahadurabad', subtitle: 'Bahadurabad Chowrangi', category: 'fast_food', lat: 24.8819, lng: 67.0677 },
  { id: 'poi-kfc-gulshan', name: 'KFC Gulshan-e-Iqbal', subtitle: 'Main University Road / Rashid Minhas', category: 'fast_food', lat: 24.9149, lng: 67.0954 },
  { id: 'poi-kfc-nn', name: 'KFC North Nazimabad', subtitle: 'Five Star Chowrangi, Block L', category: 'fast_food', lat: 24.9389, lng: 67.0468 },
  { id: 'poi-kfc-tariq', name: 'KFC Tariq Road', subtitle: 'PECHS Block 2, Tariq Road', category: 'fast_food', lat: 24.8722, lng: 67.0628 },
  { id: 'poi-kfc-garden', name: 'KFC Garden East', subtitle: 'Nishtar Road, Garden East', category: 'fast_food', lat: 24.8840, lng: 67.0289 },
  { id: 'poi-kfc-bahria', name: 'KFC Bahria Town Karachi', subtitle: 'Jinnah Avenue, Bahria Town', category: 'fast_food', lat: 25.0198, lng: 67.3108 },
  // Petrol Pumps / Gas Stations
  { id: 'poi-pso-nursery', name: 'PSO Petrol Pump Nursery', subtitle: 'Shahrah-e-Faisal, PECHS Block 6', category: 'fuel', lat: 24.8613, lng: 67.0664 },
  { id: 'poi-pso-saddar', name: 'PSO Petrol Pump Saddar', subtitle: 'M.A. Jinnah Road, Parsi Colony', category: 'fuel', lat: 24.8712, lng: 67.0340 },
  { id: 'poi-pso-nazimabad', name: 'PSO Petrol Pump Nazimabad', subtitle: 'Block 4, Nazimabad', category: 'fuel', lat: 24.9210, lng: 67.0322 },
  { id: 'poi-pso-gulshan', name: 'PSO Petrol Pump Gulshan', subtitle: 'Block 3, Gulshan-e-Iqbal', category: 'fuel', lat: 24.9278, lng: 67.0899 },
  { id: 'poi-shell-clifton', name: 'Shell Petrol Pump Clifton', subtitle: 'Teen Talwar / Clifton', category: 'fuel', lat: 24.8327, lng: 67.0352 },
  { id: 'poi-total-jauhar', name: 'Total Parco Petrol Pump Jauhar', subtitle: 'Main Jauhar Chowrangi Road', category: 'fuel', lat: 24.9108, lng: 67.1296 },
  { id: 'poi-pso-malir', name: 'PSO Petrol Pump Malir Halt', subtitle: 'Shahrah-e-Faisal, Malir Halt', category: 'fuel', lat: 24.8868, lng: 67.1715 },
  // Universities & Schools
  { id: 'poi-ku', name: 'University of Karachi (KU)', subtitle: 'Main University Road', category: 'school', lat: 24.9338, lng: 67.1218 },
  { id: 'poi-ned', name: 'NED University of Engineering & Tech', subtitle: 'Main University Road', category: 'school', lat: 24.9308, lng: 67.1128 },
  { id: 'poi-iba', name: 'IBA Karachi (Main Campus)', subtitle: 'University Enclave', category: 'school', lat: 24.9410, lng: 67.1145 },
  { id: 'poi-fast', name: 'FAST NUCES Karachi', subtitle: 'Shah Latif Town, National Highway', category: 'school', lat: 24.8569, lng: 67.2647 },
  { id: 'poi-habib', name: 'Habib University', subtitle: 'Gulistan-e-Jauhar Block 18', category: 'school', lat: 24.9052, lng: 67.1375 },
  { id: 'poi-kgs', name: 'Karachi Grammar School (Clifton)', subtitle: 'Block 5, Clifton', category: 'school', lat: 24.8211, lng: 67.0243 },
  { id: 'poi-beaconhouse', name: 'Beaconhouse School (PECHS / Jubilee)', subtitle: 'PECHS Block 6', category: 'school', lat: 24.8650, lng: 67.0680 },
  // Malls & Landmarks
  { id: 'poi-dolmen-clifton', name: 'Dolmen Mall Clifton', subtitle: 'Marine Promenade, Clifton Block 4', category: 'mall', lat: 24.8036, lng: 67.0284 },
  { id: 'poi-luckyone', name: 'LuckyOne Mall', subtitle: 'Main Rashid Minhas Road, FB Area', category: 'mall', lat: 24.9324, lng: 67.0873 },
  { id: 'poi-dolmen-tariq', name: 'Dolmen Mall Tariq Road', subtitle: 'PECHS Block 2, Tariq Road', category: 'mall', lat: 24.8725, lng: 67.0589 },
  { id: 'poi-ocean-mall', name: 'Ocean Mall & Tower', subtitle: 'Khayaban-e-Iqbal, Clifton', category: 'mall', lat: 24.8286, lng: 67.0345 },
  { id: 'poi-atrium', name: 'Atrium Mall', subtitle: 'Zaibunnisa Street, Saddar', category: 'mall', lat: 24.8548, lng: 67.0303 },
  { id: 'poi-mazar', name: 'Mazar-e-Quaid (Quaid Mausoleum)', subtitle: 'M.A. Jinnah Road, Jamshed Quarters', category: 'area', lat: 24.8754, lng: 67.0410 },
  { id: 'poi-airport', name: 'Jinnah International Airport', subtitle: 'Airport Road, Star Gate', category: 'area', lat: 24.9065, lng: 67.1608 },
  { id: 'poi-cantt-station', name: 'Karachi Cantt Railway Station', subtitle: 'Dr. Daud Pota Road, Saddar', category: 'area', lat: 24.8473, lng: 67.0405 },
  // Neighborhoods & Blocks
  { id: 'poi-dha5', name: 'DHA Phase 5 (Khayaban-e-Shahbaz)', subtitle: 'Defence Housing Authority', category: 'area', lat: 24.8030, lng: 67.0470 },
  { id: 'poi-dha6', name: 'DHA Phase 6 (Khayaban-e-Ittehad)', subtitle: 'Defence Housing Authority', category: 'area', lat: 24.7960, lng: 67.0680 },
  { id: 'poi-dha8', name: 'DHA Phase 8', subtitle: 'Defence Housing Authority', category: 'area', lat: 24.7770, lng: 67.0780 },
  { id: 'poi-gulshan-13d', name: 'Gulshan-e-Iqbal Block 13-D', subtitle: 'Gulshan Town', category: 'area', lat: 24.9165, lng: 67.0815 },
  { id: 'poi-jauhar-14', name: 'Gulistan-e-Jauhar Block 14', subtitle: 'Jauhar Town', category: 'area', lat: 24.9130, lng: 67.1220 },
  { id: 'poi-fb-14', name: 'Federal B Area Block 14 (Naseerabad)', subtitle: 'FB Area', category: 'area', lat: 24.9340, lng: 67.0660 },
  { id: 'poi-nn-h', name: 'North Nazimabad Block H', subtitle: 'North Nazimabad', category: 'area', lat: 24.9370, lng: 67.0490 },
  { id: 'poi-pechs-2', name: 'PECHS Block 2 (Tariq Road)', subtitle: 'Jamshed Town', category: 'area', lat: 24.8715, lng: 67.0580 },
  { id: 'poi-bahadurabad', name: 'Bahadurabad', subtitle: 'Gulshan / Jamshed Town', category: 'area', lat: 24.8820, lng: 67.0680 },
  { id: 'poi-korangi-4', name: 'Korangi No. 4', subtitle: 'Korangi Industrial / Residential', category: 'area', lat: 24.8280, lng: 67.1410 },
  { id: 'poi-landhi-4', name: 'Landhi No. 4', subtitle: 'Landhi Town', category: 'area', lat: 24.8430, lng: 67.1980 },
  { id: 'poi-malir-cantt', name: 'Malir Cantt', subtitle: 'Malir Cantonment', category: 'area', lat: 24.9400, lng: 67.1950 },
];

export function searchLocalKarachiPlaces(
  query: string,
  refLat = 24.8607,
  refLng = 67.0011
): KarachiPlaceResult[] {
  const q = query.trim().toLowerCase();
  const stopResults: KarachiPlaceResult[] = Object.values(STOPS).map((s) => ({
    id: `stop-${s.id}`,
    stopId: s.id,
    name: s.name,
    subtitle: `${s.area}${s.isBRTStation ? ' • Green Line BRT Station' : ' • Transit Stop'}`,
    category: 'transit',
    lat: s.lat,
    lng: s.lng,
    distanceMeters: calculateDistanceMeters(refLat, refLng, s.lat, s.lng),
  }));

  const poiResults: KarachiPlaceResult[] = CURATED_POIS.map((p) => ({
    ...p,
    distanceMeters: calculateDistanceMeters(refLat, refLng, p.lat, p.lng),
  }));

  const all = [...poiResults, ...stopResults];
  if (!q) {
    return all.sort((a, b) => (a.distanceMeters ?? 0) - (b.distanceMeters ?? 0)).slice(0, 20);
  }

  const tokens = q.split(/\s+/).filter(Boolean);
  const scored: { item: KarachiPlaceResult; score: number }[] = [];

  for (const item of all) {
    const hay = `${item.name} ${item.subtitle} ${item.category}`.toLowerCase();
    const allMatch = tokens.every((t) => hay.includes(t));
    if (!allMatch) continue;
    let score = 0;
    if (item.name.toLowerCase().startsWith(q)) score += 100;
    else if (item.name.toLowerCase().includes(q)) score += 50;
    if (item.category !== 'transit') score += 10;
    score -= (item.distanceMeters ?? 0) / 50000;
    scored.push({ item, score });
  }

  return scored
    .sort((a, b) => b.score - a.score)
    .map((s) => s.item)
    .slice(0, 15);
}

export async function searchOnlineKarachiPlaces(
  query: string,
  refLat = 24.8607,
  refLng = 67.0011
): Promise<KarachiPlaceResult[]> {
  const q = query.trim();
  if (q.length < 2) return [];

  const results: KarachiPlaceResult[] = [];
  const seen = new Set<string>();

  const addResult = (r: KarachiPlaceResult) => {
    // Keep strictly inside Greater Karachi bounds
    if (r.lat < 24.70 || r.lat > 25.25 || r.lng < 66.65 || r.lng > 67.60) return;
    const key = `${r.name.toLowerCase()}-${r.lat.toFixed(3)}-${r.lng.toFixed(3)}`;
    if (seen.has(key)) return;
    seen.add(key);
    r.distanceMeters = calculateDistanceMeters(refLat, refLng, r.lat, r.lng);
    results.push(r);
  };

  // Query Photon + Nominatim in parallel for full Karachi coverage (petrol pumps, KFC, schools, houses, streets)
  const photonUrl = `https://photon.komoot.io/api/?q=${encodeURIComponent(q + ' Karachi')}&lat=${refLat}&lon=${refLng}&limit=8`;
  const nomUrl = `https://nominatim.openstreetmap.org/search?q=${encodeURIComponent(q + ', Karachi')}&format=json&bounded=1&viewbox=66.65,24.70,67.60,25.25&limit=6`;

  const [photonRes, nomRes] = await Promise.allSettled([
    fetch(photonUrl).then((r) => (r.ok ? r.json() : null)),
    fetch(nomUrl).then((r) => (r.ok ? r.json() : null)),
  ]);

  if (photonRes.status === 'fulfilled' && photonRes.value?.features) {
    for (const f of photonRes.value.features) {
      const [lng, lat] = f.geometry?.coordinates || [];
      if (typeof lat !== 'number' || typeof lng !== 'number') continue;
      const p = f.properties || {};
      const name = p.name || p.street || p.district || q;
      const parts = [p.street, p.district, p.city].filter(Boolean);
      const subtitle = parts.join(', ') || 'Karachi, Pakistan';
      const osmVal = String(p.osm_value || '').toLowerCase();
      let category: KarachiPlaceResult['category'] = 'place';
      if (osmVal.includes('hospital') || osmVal.includes('clinic')) category = 'hospital';
      else if (osmVal.includes('fuel')) category = 'fuel';
      else if (osmVal.includes('fast_food') || osmVal.includes('restaurant')) category = 'fast_food';
      else if (osmVal.includes('school') || osmVal.includes('university') || osmVal.includes('college')) category = 'school';
      else if (osmVal.includes('mall')) category = 'mall';

      addResult({
        id: `ph-${p.osm_id || `${lat}-${lng}`}`,
        name,
        subtitle,
        category,
        lat,
        lng,
      });
    }
  }

  if (nomRes.status === 'fulfilled' && Array.isArray(nomRes.value)) {
    for (const item of nomRes.value) {
      const lat = parseFloat(item.lat);
      const lng = parseFloat(item.lon);
      if (Number.isNaN(lat) || Number.isNaN(lng)) continue;
      const disp = String(item.display_name || '').split(',').slice(0, 3).join(', ');
      const name = (item.name && String(item.name).trim()) || disp.split(',')[0] || q;
      addResult({
        id: `nom-${item.place_id}`,
        name,
        subtitle: disp || 'Karachi',
        category: 'place',
        lat,
        lng,
      });
    }
  }

  return results.sort((a, b) => (a.distanceMeters ?? 0) - (b.distanceMeters ?? 0)).slice(0, 10);
}

export async function reverseGeocodeKarachi(lat: number, lng: number): Promise<string> {
  try {
    const url = `https://nominatim.openstreetmap.org/reverse?lat=${lat}&lon=${lng}&format=json&zoom=17`;
    const res = await fetch(url);
    if (res.ok) {
      const data = await res.json();
      const addr = data.address || {};
      const parts = [
        addr.road || addr.neighbourhood || addr.suburb,
        addr.city_district || addr.town || addr.suburb,
      ].filter(Boolean);
      if (parts.length > 0) return parts.join(', ');
      if (data.display_name) return String(data.display_name).split(',').slice(0, 2).join(', ');
    }
  } catch {
    // ignore
  }
  return `Pinned Location (${lat.toFixed(4)}, ${lng.toFixed(4)})`;
}
