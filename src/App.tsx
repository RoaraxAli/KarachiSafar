import { useState, useEffect, useMemo, useCallback } from 'react';
import { RouteSearchForm } from './components/RouteSearchForm';
import { TripCard } from './components/TripCard';
import { MapView } from './components/MapView';
import { RouteExplorer } from './components/RouteExplorer';
import { NavigationMode } from './components/NavigationMode';
import { planJourneyBetweenPoints } from './lib/graphRouter';
import { reverseGeocodeKarachi } from './lib/placeSearch';
import { STOPS } from './data/transitData';
import type { TripPlan, TransitRoute, JourneyEndpoint } from './types/transit';
import { ROUTES } from './data/transitData';
import { ChevronLeft, ChevronRight, Download, Smartphone, Sparkles } from 'lucide-react';

export function App() {
  const [isSidebarOpen, setIsSidebarOpen] = useState(true);
  const [activeTab, setActiveTab] = useState<'PLANNER' | 'EXPLORER'>('PLANNER');

  const [origin, setOrigin] = useState<JourneyEndpoint | null>(null);
  const [dest, setDest] = useState<JourneyEndpoint | null>(null);
  const [userLocation, setUserLocation] = useState<{ lat: number; lng: number } | null>(null);
  const [pickMode, setPickMode] = useState<'ORIGIN' | 'DEST' | null>(null);

  const [selectedPlan, setSelectedPlan] = useState<TripPlan | null>(null);
  const [selectedExplorerRoute, setSelectedExplorerRoute] = useState<TransitRoute | null>(null);
  const [navigatingPlan, setNavigatingPlan] = useState<TripPlan | null>(null);

  const detectGps = useCallback(async (): Promise<{ lat: number; lng: number } | null> => {
    if (!('geolocation' in navigator)) return null;
    return new Promise((resolve) => {
      navigator.geolocation.getCurrentPosition(
        (pos) => {
          const coords = { lat: pos.coords.latitude, lng: pos.coords.longitude };
          setUserLocation(coords);
          resolve(coords);
        },
        () => resolve(null),
        { enableHighAccuracy: true, timeout: 7000 }
      );
    });
  }, []);

  const handleMapPick = useCallback(
    async (lat: number, lng: number) => {
      const mode = pickMode;
      setPickMode(null);
      const label = await reverseGeocodeKarachi(lat, lng);
      const ep: JourneyEndpoint = {
        id: `pin-${lat.toFixed(5)}-${lng.toFixed(5)}`,
        name: label,
        area: 'Pinned on Map',
        lat,
        lng,
        isMapPin: true,
      };
      if (mode === 'ORIGIN') setOrigin(ep);
      else if (mode === 'DEST') setDest(ep);
    },
    [pickMode]
  );

  const displayedPlans = useMemo(() => {
    if (!origin || !dest) return [];
    return planJourneyBetweenPoints(origin, dest);
  }, [origin, dest]);

  useEffect(() => {
    if (displayedPlans.length > 0) {
      setSelectedPlan(displayedPlans[0]);
    } else {
      setSelectedPlan(null);
    }
  }, [displayedPlans]);

  const stopToEndpoint = (stopId: string): JourneyEndpoint | null => {
    const s = STOPS[stopId];
    if (!s) return null;
    return {
      id: `stop-${s.id}`,
      stopId: s.id,
      name: s.name,
      area: s.area,
      lat: s.lat,
      lng: s.lng,
    };
  };

  const applyPreset = (fromId: string, toId: string) => {
    setOrigin(stopToEndpoint(fromId));
    setDest(stopToEndpoint(toId));
    setActiveTab('PLANNER');
  };

  return (
    <div className="h-screen w-screen overflow-hidden flex relative bg-slate-100 text-slate-800 font-sans">
      {/* Sidebar */}
      <aside
        className={`h-full flex flex-col z-20 bg-slate-50/95 backdrop-blur border-r border-slate-200 shadow-2xl transition-all duration-300 ease-in-out absolute sm:relative inset-y-0 left-0 ${
          isSidebarOpen
            ? 'w-full sm:w-[430px] md:w-[450px] translate-x-0'
            : 'w-0 -translate-x-full sm:translate-x-0 sm:w-0 overflow-hidden pointer-events-none border-none'
        }`}
      >
        {/* Top Brand Bar + Compact Android APK Download Button */}
        <div className="px-4 py-3 border-b border-slate-200 bg-white flex items-center justify-between gap-2 flex-shrink-0">
          <div
            className="flex items-center gap-2.5 cursor-pointer select-none"
            onClick={() => setActiveTab('PLANNER')}
          >
            <img
              src="/bus_logo.png"
              alt="Karachi Safar"
              className="w-9 h-9 rounded-xl border border-slate-200 object-cover shadow-xs"
            />
            <div>
              <h1 className="text-base font-extrabold text-slate-900 tracking-tight leading-tight">
                Karachi Safar
              </h1>
              <p className="text-[11px] text-slate-500 leading-none">
                BRT • Red Bus • EV • Coaches
              </p>
            </div>
          </div>

          <div className="flex items-center gap-1.5">
            <a
              href="/apk/karachi-safar-universal.apk"
              download="KarachiSafar.apk"
              className="flex items-center gap-1 px-2.5 py-1.5 rounded-xl bg-emerald-50 hover:bg-emerald-100 text-emerald-800 border border-emerald-200 text-[11px] font-bold transition"
              title="Download Karachi Safar Android App (.apk)"
            >
              <Smartphone className="w-3.5 h-3.5" />
              <span>App</span>
              <Download className="w-3 h-3" />
            </a>
            <button
              type="button"
              onClick={() => setIsSidebarOpen(false)}
              className="p-1.5 rounded-lg hover:bg-slate-100 text-slate-500 hover:text-slate-800 transition cursor-pointer"
              title="Collapse Sidebar"
            >
              <ChevronLeft className="w-4 h-4" />
            </button>
          </div>
        </div>

        {/* Tab Bar */}
        <div className="flex items-center border-b border-slate-200 bg-white px-3 py-2 gap-1.5 flex-shrink-0 text-xs">
          <button
            type="button"
            onClick={() => {
              setActiveTab('PLANNER');
              setSelectedExplorerRoute(null);
            }}
            className={`flex-1 py-2 px-3 rounded-xl font-bold transition cursor-pointer text-center ${
              activeTab === 'PLANNER'
                ? 'bg-blue-600 text-white shadow-xs'
                : 'bg-slate-100 text-slate-600 hover:text-slate-900'
            }`}
          >
            Find Route
          </button>
          <button
            type="button"
            onClick={() => setActiveTab('EXPLORER')}
            className={`flex-1 py-2 px-3 rounded-xl font-bold transition cursor-pointer text-center ${
              activeTab === 'EXPLORER'
                ? 'bg-blue-600 text-white shadow-xs'
                : 'bg-slate-100 text-slate-600 hover:text-slate-900'
            }`}
          >
            All {ROUTES.length} Routes
          </button>
        </div>

        {/* Sidebar Body */}
        <div className="flex-1 overflow-y-auto p-3.5 space-y-3.5">
          {activeTab === 'PLANNER' ? (
            <>
              <RouteSearchForm
                origin={origin}
                dest={dest}
                userLocation={userLocation}
                pickMode={pickMode}
                setOrigin={setOrigin}
                setDest={setDest}
                setPickMode={setPickMode}
                onDetectGps={detectGps}
              />

              {origin && dest ? (
                <div className="space-y-2.5">
                  <div className="flex items-center justify-between px-1">
                    <span className="text-[11px] font-bold uppercase tracking-wider text-slate-500">
                      {displayedPlans.length} Route Option{displayedPlans.length === 1 ? '' : 's'}
                    </span>
                    <span className="text-[11px] text-slate-400">
                      Fastest & Cheapest
                    </span>
                  </div>
                  {displayedPlans.map((plan) => (
                    <TripCard
                      key={plan.id}
                      plan={plan}
                      isSelected={selectedPlan?.id === plan.id}
                      onSelect={(p) => setSelectedPlan(p)}
                      onStartNavigation={(p) => setNavigatingPlan(p)}
                    />
                  ))}
                </div>
              ) : (
                <div className="bg-white rounded-2xl border border-slate-200 p-4 space-y-3">
                  <div className="flex items-center gap-2 text-xs font-bold text-slate-800">
                    <Sparkles className="w-4 h-4 text-blue-600" />
                    <span>Popular Karachi Trips</span>
                  </div>
                  <div className="space-y-1.5">
                    {[
                      { label: 'Erum Shopping Mall → Numaish (Green Line BRT)', from: 'erum-shopping', to: 'numaish-chowrangi' },
                      { label: 'Bahria Town → Malir Halt (EV-2)', from: 'bahria-town-gate', to: 'malir-halt' },
                      { label: 'Dolmen Mall Clifton → LuckyOne / NIPA', from: 'dolmen-mall-clifton', to: 'nipa-chowrangi' },
                    ].map((preset) => (
                      <button
                        key={preset.label}
                        type="button"
                        onClick={() => applyPreset(preset.from, preset.to)}
                        className="w-full text-left px-3 py-2 rounded-xl bg-slate-50 hover:bg-blue-50 border border-slate-200 hover:border-blue-200 text-xs font-medium text-slate-700 hover:text-blue-800 transition cursor-pointer"
                      >
                        {preset.label}
                      </button>
                    ))}
                  </div>
                  <p className="text-[11px] text-slate-400 leading-relaxed">
                    Search any home block, KFC, petrol pump, school, or hospital in Karachi—or tap the crosshair icon to pin directly on the map.
                  </p>
                </div>
              )}
            </>
          ) : (
            <RouteExplorer
              selectedRouteId={selectedExplorerRoute?.id ?? null}
              onSelectRoute={(r) => setSelectedExplorerRoute(r)}
              onSetAsOrigin={(stopId) => {
                setOrigin(stopToEndpoint(stopId));
                setActiveTab('PLANNER');
                setSelectedExplorerRoute(null);
              }}
              onSetAsDestination={(stopId) => {
                setDest(stopToEndpoint(stopId));
                setActiveTab('PLANNER');
                setSelectedExplorerRoute(null);
              }}
            />
          )}
        </div>
      </aside>

      {/* Expand Sidebar Button */}
      {!isSidebarOpen && (
        <button
          type="button"
          onClick={() => setIsSidebarOpen(true)}
          className="absolute top-3 left-3 z-30 flex items-center gap-2 px-3 py-2 rounded-xl bg-white hover:bg-slate-50 text-slate-900 border border-slate-200 shadow-lg transition cursor-pointer"
        >
          <ChevronRight className="w-4 h-4" />
          <span className="text-xs font-bold">Karachi Safar</span>
        </button>
      )}

      {/* Map Canvas */}
      <main className="flex-1 h-full relative">
        <MapView
          selectedPlan={activeTab === 'PLANNER' ? selectedPlan : null}
          selectedRoute={activeTab === 'EXPLORER' ? selectedExplorerRoute : null}
          origin={activeTab === 'PLANNER' ? origin : null}
          dest={activeTab === 'PLANNER' ? dest : null}
          userLocation={userLocation}
          pickMode={pickMode}
          onMapPick={handleMapPick}
          onDetectGps={() => {
            detectGps();
          }}
          className="w-full h-full"
        />
      </main>

      {/* Navigation Overlay */}
      {navigatingPlan && (
        <NavigationMode
          plan={navigatingPlan}
          onExit={() => setNavigatingPlan(null)}
        />
      )}
    </div>
  );
}

export default App;
