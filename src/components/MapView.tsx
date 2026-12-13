import { useEffect, useRef, useState } from 'react';
import L from 'leaflet';
import 'leaflet/dist/leaflet.css';
import type { TripPlan, TransitRoute, JourneyEndpoint } from '../types/transit';
import { STOPS, ROUTES } from '../data/transitData';
import { ROAD_POLYLINES } from '../data/roadPolylines';
import { Layers, Navigation } from 'lucide-react';

interface MapViewProps {
  selectedPlan: TripPlan | null;
  selectedRoute: TransitRoute | null;
  origin: JourneyEndpoint | null;
  dest: JourneyEndpoint | null;
  userLocation: { lat: number; lng: number } | null;
  pickMode: 'ORIGIN' | 'DEST' | null;
  onMapPick: (lat: number, lng: number) => void;
  onDetectGps: () => void;
  className?: string;
}

export const MapView: React.FC<MapViewProps> = ({
  selectedPlan,
  selectedRoute,
  origin,
  dest,
  userLocation,
  pickMode,
  onMapPick,
  onDetectGps,
  className,
}) => {
  const mapContainerRef = useRef<HTMLDivElement | null>(null);
  const mapInstanceRef = useRef<L.Map | null>(null);
  const layerGroupRef = useRef<L.LayerGroup | null>(null);
  const tileLayerRef = useRef<L.TileLayer | null>(null);
  const pickModeRef = useRef(pickMode);
  const onMapPickRef = useRef(onMapPick);

  const [showAllCorridors, setShowAllCorridors] = useState(false);
  const [mapStyle, setMapStyle] = useState<'STREET' | 'DARK'>('STREET');

  pickModeRef.current = pickMode;
  onMapPickRef.current = onMapPick;

  useEffect(() => {
    if (!mapContainerRef.current || mapInstanceRef.current) return;

    const map = L.map(mapContainerRef.current, {
      center: [24.875, 67.06],
      zoom: 12,
      zoomControl: false,
    });

    L.control.zoom({ position: 'bottomright' }).addTo(map);

    const streetLayer = L.tileLayer(
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      {
        attribution: '&copy; OpenStreetMap contributors',
        maxZoom: 19,
      }
    ).addTo(map);

    tileLayerRef.current = streetLayer;
    mapInstanceRef.current = map;
    layerGroupRef.current = L.layerGroup().addTo(map);

    map.on('click', (e: L.LeafletMouseEvent) => {
      if (pickModeRef.current) {
        onMapPickRef.current(e.latlng.lat, e.latlng.lng);
      }
    });

    return () => {
      map.remove();
      mapInstanceRef.current = null;
      layerGroupRef.current = null;
    };
  }, []);

  // Update cursor when pickMode active
  useEffect(() => {
    if (!mapContainerRef.current) return;
    mapContainerRef.current.style.cursor = pickMode ? 'crosshair' : '';
  }, [pickMode]);

  // Switch Basemap style
  useEffect(() => {
    const map = mapInstanceRef.current;
    if (!map) return;
    if (tileLayerRef.current) map.removeLayer(tileLayerRef.current);

    const url =
      mapStyle === 'DARK'
        ? 'https://a.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png'
        : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

    tileLayerRef.current = L.tileLayer(url, {
      attribution: '&copy; OpenStreetMap contributors',
      maxZoom: 19,
    }).addTo(map);
    tileLayerRef.current.bringToBack();
  }, [mapStyle]);

  // Render corridors, plan, GPS, origin/dest pins
  useEffect(() => {
    const map = mapInstanceRef.current;
    const layerGroup = layerGroupRef.current;
    if (!map || !layerGroup) return;

    layerGroup.clearLayers();
    const bounds = L.latLngBounds([]);

    // 1. Optional All-Corridors Mesh
    if (showAllCorridors) {
      for (const route of ROUTES) {
        const roadPts = ROAD_POLYLINES[route.id];
        if (!roadPts || roadPts.length < 2) continue;
        L.polyline(roadPts, {
          color: route.color,
          weight: route.category === 'BRT' ? 5 : 2.5,
          opacity: 0.55,
        })
          .bindPopup(
            `<div style="font-weight:700;font-size:12px;">${route.code}: ${route.name}</div>`
          )
          .addTo(layerGroup);
      }
    }

    // 2. Live GPS Blue Dot
    if (userLocation) {
      const gpsIcon = L.divIcon({
        className: 'gps-dot-marker',
        html: `<div style="width:18px;height:18px;border-radius:50%;background:#2563eb;border:3px solid #fff;box-shadow:0 0 0 6px rgba(37,99,235,0.22),0 2px 6px rgba(0,0,0,0.3);"></div>`,
        iconSize: [18, 18],
        iconAnchor: [9, 9],
      });
      L.marker([userLocation.lat, userLocation.lng], { icon: gpsIcon, zIndexOffset: 900 })
        .bindPopup('<div style="font-weight:700;font-size:12px;">Your Current Location</div>')
        .addTo(layerGroup);
    }

    // 3. Selected Route from Explorer
    if (selectedRoute && !selectedPlan) {
      const roadPts = ROAD_POLYLINES[selectedRoute.id];
      const latLngs: [number, number][] =
        roadPts && roadPts.length >= 2
          ? roadPts
          : selectedRoute.stops
              .map((sid) => STOPS[sid])
              .filter(Boolean)
              .map((s) => [s.lat, s.lng]);

      latLngs.forEach((p) => bounds.extend(p));

      if (latLngs.length >= 2) {
        L.polyline(latLngs, {
          color: selectedRoute.color,
          weight: 9,
          opacity: 0.25,
          lineCap: 'round',
        }).addTo(layerGroup);

        L.polyline(latLngs, {
          color: selectedRoute.color,
          weight: 5,
          opacity: 0.95,
          lineCap: 'round',
          lineJoin: 'round',
        }).addTo(layerGroup);
      }

      selectedRoute.stops.forEach((sid, idx) => {
        const s = STOPS[sid];
        if (!s) return;
        const isEnd = idx === 0 || idx === selectedRoute.stops.length - 1;
        const icon = L.divIcon({
          className: 'explorer-stop-marker',
          html: isEnd
            ? `<div style="background:${idx === 0 ? '#059669' : '#dc2626'};color:#fff;width:24px;height:24px;border-radius:50%;border:2.5px solid #fff;display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:800;box-shadow:0 2px 6px rgba(0,0,0,0.35);">${idx === 0 ? 'S' : 'E'}</div>`
            : `<div style="background:#fff;width:9px;height:9px;border-radius:50%;border:2.5px solid ${selectedRoute.color};box-shadow:0 1px 3px rgba(0,0,0,0.3);"></div>`,
          iconSize: isEnd ? [24, 24] : [9, 9],
          iconAnchor: isEnd ? [12, 12] : [4.5, 4.5],
        });
        L.marker([s.lat, s.lng], { icon, zIndexOffset: isEnd ? 800 : 300 })
          .bindPopup(
            `<div style="font-weight:700;font-size:12px;">${idx + 1}. ${s.name}</div><div style="font-size:11px;color:#64748b;">${s.area}</div>`
          )
          .addTo(layerGroup);
      });
    }

    // 4. Active Planned Trip Legs
    if (selectedPlan) {
      selectedPlan.legs.forEach((leg) => {
        const pts = leg.polyline;
        pts.forEach((p) => bounds.extend(p));

        if (leg.mode === 'WALK') {
          L.polyline(pts, {
            color: '#64748b',
            weight: 4,
            dashArray: '6, 8',
            opacity: 0.85,
          }).addTo(layerGroup);
        } else if (leg.mode === 'BYKEA') {
          L.polyline(pts, {
            color: '#059669',
            weight: 4.5,
            dashArray: '10, 6',
            opacity: 0.9,
          }).addTo(layerGroup);
        } else {
          L.polyline(pts, {
            color: leg.color,
            weight: 10,
            opacity: 0.25,
            lineCap: 'round',
          }).addTo(layerGroup);

          L.polyline(pts, {
            color: leg.color,
            weight: 5.5,
            opacity: 0.95,
            lineCap: 'round',
            lineJoin: 'round',
          }).addTo(layerGroup);

          // Boarding & alighting stop badges
          [leg.fromStop, leg.toStop].forEach((st, i) => {
            const badge = L.divIcon({
              className: 'leg-stop-badge',
              html: `<div style="background:#fff;border:3px solid ${leg.color};width:14px;height:14px;border-radius:50%;box-shadow:0 2px 5px rgba(0,0,0,0.35);"></div>`,
              iconSize: [14, 14],
              iconAnchor: [7, 7],
            });
            L.marker([st.lat, st.lng], { icon: badge, zIndexOffset: 700 })
              .bindPopup(
                `<div style="font-weight:700;font-size:12px;">${i === 0 ? 'Board' : 'Alight'}: ${st.name}</div><div style="font-size:11px;color:#475569;">${leg.routeCode || ''}</div>`
              )
              .addTo(layerGroup);
          });
        }
      });
    }

    // 5. Origin & Destination Pins
    if (origin) {
      bounds.extend([origin.lat, origin.lng]);
      const origIcon = L.divIcon({
        className: 'origin-pin',
        html: `<div style="background:#059669;width:26px;height:26px;border-radius:50%;border:2.5px solid #fff;display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:800;color:#fff;box-shadow:0 2px 8px rgba(0,0,0,0.4);">A</div>`,
        iconSize: [26, 26],
        iconAnchor: [13, 13],
      });
      L.marker([origin.lat, origin.lng], { icon: origIcon, zIndexOffset: 1000 })
        .bindPopup(`<div style="font-weight:700;font-size:12px;">Origin: ${origin.name}</div>`)
        .addTo(layerGroup);
    }

    if (dest) {
      bounds.extend([dest.lat, dest.lng]);
      const destIcon = L.divIcon({
        className: 'dest-pin',
        html: `<div style="background:#e11d48;width:26px;height:26px;border-radius:50%;border:2.5px solid #fff;display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:800;color:#fff;box-shadow:0 2px 8px rgba(225,29,72,0.5);">B</div>`,
        iconSize: [26, 26],
        iconAnchor: [13, 13],
      });
      L.marker([dest.lat, dest.lng], { icon: destIcon, zIndexOffset: 1000 })
        .bindPopup(`<div style="font-weight:700;font-size:12px;">Destination: ${dest.name}</div>`)
        .addTo(layerGroup);
    }

    if (bounds.isValid()) {
      map.fitBounds(bounds, { padding: [60, 60], maxZoom: 15 });
    }
  }, [selectedPlan, selectedRoute, showAllCorridors, origin, dest, userLocation]);

  return (
    <div className={className || 'relative w-full h-full'}>
      <div ref={mapContainerRef} className="w-full h-full" />

      {/* Top-Right Map Controls */}
      <div className="absolute top-3 right-3 z-[400] flex flex-wrap items-center gap-2">
        <button
          type="button"
          onClick={() => setShowAllCorridors(!showAllCorridors)}
          className={`flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-xs font-semibold border shadow-sm transition cursor-pointer ${
            showAllCorridors
              ? 'bg-slate-900 text-white border-slate-900'
              : 'bg-white/95 backdrop-blur text-slate-700 border-slate-200 hover:bg-white'
          }`}
        >
          <Layers className="w-3.5 h-3.5" />
          <span>{showAllCorridors ? 'Hide Network' : 'All 33 Routes'}</span>
        </button>

        <button
          type="button"
          onClick={() => setMapStyle(mapStyle === 'DARK' ? 'STREET' : 'DARK')}
          className="flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-xs font-semibold border bg-white/95 backdrop-blur text-slate-700 border-slate-200 hover:bg-white shadow-sm transition cursor-pointer"
        >
          <span>{mapStyle === 'DARK' ? '🗺️ Street' : '🌙 Dark'}</span>
        </button>
      </div>

      {/* Floating GPS Locate Me Button */}
      <button
        type="button"
        onClick={onDetectGps}
        title="Center on My GPS Location"
        className="absolute bottom-24 right-3 z-[400] p-2.5 rounded-xl bg-white hover:bg-blue-50 text-blue-600 border border-slate-200 shadow-md transition cursor-pointer"
      >
        <Navigation className="w-4 h-4" />
      </button>

      {/* Bottom Legend */}
      <div className="absolute bottom-3 left-3 z-[400] bg-white/95 backdrop-blur-md px-3 py-1.5 rounded-xl border border-slate-200 shadow-md text-[11px] flex items-center flex-wrap gap-x-3 gap-y-1 text-slate-700">
        <span className="flex items-center gap-1 font-medium">
          <span className="w-2.5 h-2.5 rounded-full bg-emerald-600" />
          <span>BRT / Bykea</span>
        </span>
        <span className="flex items-center gap-1 font-medium">
          <span className="w-2.5 h-2.5 rounded-full bg-rose-600" />
          <span>Red Bus</span>
        </span>
        <span className="flex items-center gap-1 font-medium">
          <span className="w-2.5 h-2.5 rounded-full bg-teal-600" />
          <span>EV Bus</span>
        </span>
        <span className="flex items-center gap-1 text-slate-600 font-medium">
          <span className="w-3 border-t-2 border-dashed border-slate-500" />
          <span>Walk</span>
        </span>
      </div>
    </div>
  );
};
