import { useState, useEffect, useMemo } from 'react';
import {
  ArrowUpDown,
  Search,
  MapPin,
  Navigation,
  Crosshair,
  Loader2,
  Building2,
  Fuel,
  Utensils,
  GraduationCap,
  ShoppingBag,
  Bus,
  X,
} from 'lucide-react';
import type { JourneyEndpoint } from '../types/transit';
import {
  searchLocalKarachiPlaces,
  searchOnlineKarachiPlaces,
  reverseGeocodeKarachi,
  type KarachiPlaceResult,
} from '../lib/placeSearch';

interface RouteSearchFormProps {
  origin: JourneyEndpoint | null;
  dest: JourneyEndpoint | null;
  userLocation: { lat: number; lng: number } | null;
  pickMode: 'ORIGIN' | 'DEST' | null;
  setOrigin: (ep: JourneyEndpoint | null) => void;
  setDest: (ep: JourneyEndpoint | null) => void;
  setPickMode: (mode: 'ORIGIN' | 'DEST' | null) => void;
  onDetectGps: () => Promise<{ lat: number; lng: number } | null>;
}

function CategoryIcon({ cat }: { cat: KarachiPlaceResult['category'] }) {
  switch (cat) {
    case 'hospital':
      return <Building2 className="w-3.5 h-3.5 text-rose-600 flex-shrink-0" />;
    case 'fast_food':
      return <Utensils className="w-3.5 h-3.5 text-orange-600 flex-shrink-0" />;
    case 'fuel':
      return <Fuel className="w-3.5 h-3.5 text-amber-600 flex-shrink-0" />;
    case 'school':
      return <GraduationCap className="w-3.5 h-3.5 text-indigo-600 flex-shrink-0" />;
    case 'mall':
      return <ShoppingBag className="w-3.5 h-3.5 text-pink-600 flex-shrink-0" />;
    case 'transit':
      return <Bus className="w-3.5 h-3.5 text-emerald-600 flex-shrink-0" />;
    default:
      return <MapPin className="w-3.5 h-3.5 text-blue-600 flex-shrink-0" />;
  }
}

export const RouteSearchForm: React.FC<RouteSearchFormProps> = ({
  origin,
  dest,
  userLocation,
  pickMode,
  setOrigin,
  setDest,
  setPickMode,
  onDetectGps,
}) => {
  const [openField, setOpenField] = useState<'ORIGIN' | 'DEST' | null>(null);
  const [query, setQuery] = useState('');
  const [onlineResults, setOnlineResults] = useState<KarachiPlaceResult[]>([]);
  const [isSearchingOnline, setIsSearchingOnline] = useState(false);
  const [isLocating, setIsLocating] = useState(false);

  const refLat = userLocation?.lat ?? 24.8607;
  const refLng = userLocation?.lng ?? 67.0011;

  const localResults = useMemo(() => {
    if (!openField) return [];
    return searchLocalKarachiPlaces(query, refLat, refLng);
  }, [openField, query, refLat, refLng]);

  useEffect(() => {
    if (!openField || query.trim().length < 2) {
      setOnlineResults([]);
      setIsSearchingOnline(false);
      return;
    }
    const timer = setTimeout(async () => {
      setIsSearchingOnline(true);
      const res = await searchOnlineKarachiPlaces(query, refLat, refLng);
      setOnlineResults(res);
      setIsSearchingOnline(false);
    }, 260);
    return () => clearTimeout(timer);
  }, [openField, query, refLat, refLng]);

  const combinedResults = useMemo(() => {
    const seen = new Set(localResults.map((r) => `${r.name.toLowerCase()}-${r.lat.toFixed(3)}`));
    const merged = [...localResults];
    for (const r of onlineResults) {
      const k = `${r.name.toLowerCase()}-${r.lat.toFixed(3)}`;
      if (!seen.has(k)) {
        seen.add(k);
        merged.push(r);
      }
    }
    return merged.slice(0, 18);
  }, [localResults, onlineResults]);

  const handleSelectPlace = (place: KarachiPlaceResult) => {
    const ep: JourneyEndpoint = {
      id: place.id,
      stopId: place.stopId,
      name: place.name,
      area: place.subtitle,
      lat: place.lat,
      lng: place.lng,
    };
    if (openField === 'ORIGIN') setOrigin(ep);
    else if (openField === 'DEST') setDest(ep);
    setOpenField(null);
    setQuery('');
  };

  const handleUseMyLocation = async (target: 'ORIGIN' | 'DEST') => {
    setIsLocating(true);
    const coords = await onDetectGps();
    if (coords) {
      const label = await reverseGeocodeKarachi(coords.lat, coords.lng);
      const ep: JourneyEndpoint = {
        id: 'gps-my-location',
        name: `My Location (${label})`,
        area: 'Current GPS Location',
        lat: coords.lat,
        lng: coords.lng,
        isCurrentLocation: true,
      };
      if (target === 'ORIGIN') setOrigin(ep);
      else setDest(ep);
    }
    setIsLocating(false);
    setOpenField(null);
  };

  const handleSwap = () => {
    const prevO = origin;
    setOrigin(dest);
    setDest(prevO);
  };

  return (
    <div className="bg-white rounded-2xl border border-slate-200/90 shadow-sm p-3.5 space-y-2.5 relative">
      {/* Quick Actions Bar */}
      <div className="flex items-center justify-between gap-2">
        <span className="text-[11px] font-bold uppercase tracking-wider text-slate-400">
          Plan Your Trip
        </span>
        <button
          type="button"
          onClick={() => handleUseMyLocation('ORIGIN')}
          disabled={isLocating}
          className="flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-blue-50 hover:bg-blue-100 text-blue-700 text-[11px] font-semibold transition cursor-pointer disabled:opacity-60"
        >
          {isLocating ? (
            <Loader2 className="w-3 h-3 animate-spin" />
          ) : (
            <Navigation className="w-3 h-3" />
          )}
          <span>Use My Location</span>
        </button>
      </div>

      {/* Origin Field */}
      <div className="relative">
        <div className="flex items-center gap-1.5">
          <button
            type="button"
            onClick={() => {
              setOpenField(openField === 'ORIGIN' ? null : 'ORIGIN');
              setQuery('');
              setPickMode(null);
            }}
            className={`flex-1 bg-slate-50 hover:bg-slate-100/90 border rounded-xl px-3 py-2 text-left flex items-center justify-between cursor-pointer transition ${
              openField === 'ORIGIN' ? 'border-blue-500 ring-2 ring-blue-100' : 'border-slate-200'
            }`}
          >
            <div className="flex items-center gap-2.5 overflow-hidden">
              <div
                className={`w-2.5 h-2.5 rounded-full flex-shrink-0 ${
                  origin?.isCurrentLocation ? 'bg-blue-600 ring-4 ring-blue-100' : 'bg-emerald-600'
                }`}
              />
              <div className="truncate">
                <div className="text-[10px] uppercase font-bold text-slate-400 tracking-wider">
                  From
                </div>
                <div className="text-xs sm:text-sm font-semibold text-slate-900 truncate">
                  {origin ? origin.name : <span className="text-slate-400 font-normal">Search home, street, KFC, hospital, stop...</span>}
                </div>
              </div>
            </div>
            <Search className="w-3.5 h-3.5 text-slate-400 flex-shrink-0" />
          </button>
          <button
            type="button"
            onClick={() => setPickMode(pickMode === 'ORIGIN' ? null : 'ORIGIN')}
            title="Pin Origin on Map"
            className={`p-2.5 rounded-xl border transition cursor-pointer ${
              pickMode === 'ORIGIN'
                ? 'bg-emerald-600 text-white border-emerald-600 shadow-sm'
                : 'bg-slate-50 hover:bg-slate-100 text-slate-600 border-slate-200'
            }`}
          >
            <Crosshair className="w-4 h-4" />
          </button>
        </div>
      </div>

      {/* Swap Divider */}
      <div className="flex items-center justify-between -my-1 px-1">
        <div className="h-px bg-slate-100 flex-1" />
        <button
          type="button"
          onClick={handleSwap}
          className="mx-2 p-1 rounded-full bg-white border border-slate-200 hover:border-slate-400 text-slate-500 hover:text-slate-900 transition shadow-xs cursor-pointer"
          title="Swap Origin & Destination"
        >
          <ArrowUpDown className="w-3.5 h-3.5" />
        </button>
        <div className="h-px bg-slate-100 flex-1" />
      </div>

      {/* Destination Field */}
      <div className="relative">
        <div className="flex items-center gap-1.5">
          <button
            type="button"
            onClick={() => {
              setOpenField(openField === 'DEST' ? null : 'DEST');
              setQuery('');
              setPickMode(null);
            }}
            className={`flex-1 bg-slate-50 hover:bg-slate-100/90 border rounded-xl px-3 py-2 text-left flex items-center justify-between cursor-pointer transition ${
              openField === 'DEST' ? 'border-rose-500 ring-2 ring-rose-100' : 'border-slate-200'
            }`}
          >
            <div className="flex items-center gap-2.5 overflow-hidden">
              <div className="w-2.5 h-2.5 rounded-full bg-rose-600 flex-shrink-0" />
              <div className="truncate">
                <div className="text-[10px] uppercase font-bold text-slate-400 tracking-wider">
                  To
                </div>
                <div className="text-xs sm:text-sm font-semibold text-slate-900 truncate">
                  {dest ? dest.name : <span className="text-slate-400 font-normal">Where in Karachi? (KFC, pump, school, block...)</span>}
                </div>
              </div>
            </div>
            <Search className="w-3.5 h-3.5 text-slate-400 flex-shrink-0" />
          </button>
          <button
            type="button"
            onClick={() => setPickMode(pickMode === 'DEST' ? null : 'DEST')}
            title="Pin Destination on Map"
            className={`p-2.5 rounded-xl border transition cursor-pointer ${
              pickMode === 'DEST'
                ? 'bg-rose-600 text-white border-rose-600 shadow-sm'
                : 'bg-slate-50 hover:bg-slate-100 text-slate-600 border-slate-200'
            }`}
          >
            <Crosshair className="w-4 h-4" />
          </button>
        </div>
      </div>

      {/* Map Pick Banner */}
      {pickMode && (
        <div className="flex items-center justify-between px-3 py-1.5 rounded-lg bg-slate-900 text-white text-[11px] font-medium">
          <span>Click anywhere on the map to set {pickMode === 'ORIGIN' ? 'Origin' : 'Destination'}</span>
          <button type="button" onClick={() => setPickMode(null)} className="text-slate-300 hover:text-white cursor-pointer">
            <X className="w-3.5 h-3.5" />
          </button>
        </div>
      )}

      {/* Unified Search Dropdown */}
      {openField && (
        <div className="bg-white border border-slate-200 rounded-xl shadow-xl z-50 p-2 space-y-1.5">
          <div className="flex items-center gap-1.5">
            <input
              type="text"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder={`Search any place in Karachi for ${openField === 'ORIGIN' ? 'start' : 'destination'}...`}
              className="flex-1 bg-slate-50 text-slate-900 rounded-lg px-3 py-2 text-xs border border-slate-300 focus:outline-none focus:border-blue-600"
              autoFocus
            />
            <button
              type="button"
              onClick={() => setOpenField(null)}
              className="p-2 rounded-lg text-slate-400 hover:text-slate-700 hover:bg-slate-100 cursor-pointer"
            >
              <X className="w-4 h-4" />
            </button>
          </div>

          <div className="flex items-center gap-1.5">
            <button
              type="button"
              onClick={() => handleUseMyLocation(openField)}
              className="flex-1 flex items-center justify-center gap-1.5 py-1.5 px-2 rounded-lg bg-blue-50 hover:bg-blue-100 text-blue-700 text-[11px] font-semibold transition cursor-pointer"
            >
              <Navigation className="w-3 h-3" />
              <span>Use My GPS Location</span>
            </button>
            <button
              type="button"
              onClick={() => {
                setPickMode(openField);
                setOpenField(null);
              }}
              className="flex-1 flex items-center justify-center gap-1.5 py-1.5 px-2 rounded-lg bg-slate-100 hover:bg-slate-200 text-slate-800 text-[11px] font-semibold transition cursor-pointer"
            >
              <Crosshair className="w-3 h-3" />
              <span>Pin on Map</span>
            </button>
          </div>

          <div className="max-h-64 overflow-y-auto space-y-0.5 pr-0.5">
            {isSearchingOnline && (
              <div className="flex items-center gap-1.5 px-2 py-1 text-[11px] text-blue-600">
                <Loader2 className="w-3 h-3 animate-spin" />
                <span>Searching all of Karachi...</span>
              </div>
            )}
            {combinedResults.length === 0 && !isSearchingOnline && (
              <div className="text-xs text-slate-400 text-center py-4">
                No match yet — try typing a street, block, KFC, PSO, hospital, or pin on map.
              </div>
            )}
            {combinedResults.map((place) => (
              <button
                key={place.id}
                type="button"
                onClick={() => handleSelectPlace(place)}
                className="w-full text-left px-2.5 py-2 rounded-lg hover:bg-slate-100 transition flex items-center justify-between gap-2 cursor-pointer"
              >
                <div className="flex items-center gap-2.5 overflow-hidden">
                  <CategoryIcon cat={place.category} />
                  <div className="truncate">
                    <div className="text-xs font-semibold text-slate-900 truncate">{place.name}</div>
                    <div className="text-[10px] text-slate-500 truncate">{place.subtitle}</div>
                  </div>
                </div>
                {typeof place.distanceMeters === 'number' && (
                  <span className="text-[10px] font-mono text-slate-400 flex-shrink-0">
                    {place.distanceMeters < 1000
                      ? `${place.distanceMeters}m`
                      : `${(place.distanceMeters / 1000).toFixed(1)}km`}
                  </span>
                )}
              </button>
            ))}
          </div>
        </div>
      )}
    </div>
  );
};
