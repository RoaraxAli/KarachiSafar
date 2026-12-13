import { useState, Fragment } from 'react';
import type { TripPlan, TransitMode } from '../types/transit';
import { ChevronDown, ChevronUp, ArrowRight, Navigation, Shuffle } from 'lucide-react';

interface TripCardProps {
  plan: TripPlan;
  isSelected: boolean;
  onSelect: (plan: TripPlan) => void;
  onStartNavigation: (plan: TripPlan) => void;
}

export const TripCard: React.FC<TripCardProps> = ({
  plan,
  isSelected,
  onSelect,
  onStartNavigation,
}) => {
  const [isExpanded, setIsExpanded] = useState(false);

  const getTagBadge = (tag: TripPlan['tag']) => {
    switch (tag) {
      case 'FASTEST_AND_CHEAPEST':
        return {
          label: '⚡ Fastest & 💰 Cheapest',
          cls: 'bg-gradient-to-r from-emerald-50 to-amber-50 text-emerald-900 border-emerald-300',
        };
      case 'FASTEST':
        return {
          label: '⚡ Fastest Route',
          cls: 'bg-blue-50 text-blue-800 border-blue-200',
        };
      case 'CHEAPEST':
        return {
          label: '💰 Cheapest Route',
          cls: 'bg-amber-50 text-amber-800 border-amber-200',
        };
      case 'DIRECT':
        return {
          label: 'Direct',
          cls: 'bg-emerald-50 text-emerald-800 border-emerald-200',
        };
      default:
        return {
          label: 'Alternative',
          cls: 'bg-slate-100 text-slate-700 border-slate-200',
        };
    }
  };

  const getBadgeStyle = (mode: TransitMode) => {
    switch (mode) {
      case 'BRT':
        return 'bg-emerald-50 text-emerald-800 border-emerald-200';
      case 'RED_BUS':
        return 'bg-rose-50 text-rose-800 border-rose-200';
      case 'EV_BUS':
        return 'bg-teal-50 text-teal-800 border-teal-200';
      case 'LOCAL_BUS':
        return 'bg-amber-50 text-amber-800 border-amber-200';
      case 'BYKEA':
        return 'bg-emerald-50 text-emerald-700 border-emerald-300';
      default:
        return 'bg-slate-100 text-slate-700 border-slate-200';
    }
  };

  const tagInfo = getTagBadge(plan.tag);

  return (
    <div
      onClick={() => onSelect(plan)}
      className={`rounded-2xl border p-3.5 transition-all cursor-pointer ${
        isSelected
          ? 'bg-white border-blue-600 shadow-md ring-2 ring-blue-600/15'
          : 'bg-white border-slate-200 hover:border-slate-300 hover:shadow-sm'
      }`}
    >
      {/* Top Row: Tag, Title, Duration + Fare */}
      <div className="flex items-start justify-between gap-2 mb-2">
        <div className="min-w-0">
          <span className={`inline-block text-[10px] font-bold px-2 py-0.5 rounded-full border ${tagInfo.cls}`}>
            {tagInfo.label}
          </span>
          <h3 className="text-xs sm:text-sm font-bold text-slate-900 mt-1.5 leading-snug truncate">
            {plan.title}
          </h3>
        </div>

        <div className="text-right flex-shrink-0">
          <div className="flex items-baseline justify-end gap-1.5">
            <span className="text-sm sm:text-base font-extrabold text-emerald-700 bg-emerald-50 px-2 py-0.5 rounded-lg border border-emerald-200">
              Rs {plan.totalFarePKR}
            </span>
            <span className="text-base sm:text-lg font-extrabold text-slate-900">
              {plan.totalDurationMinutes}<span className="text-[11px] font-medium text-slate-500 ml-0.5">min</span>
            </span>
          </div>
          <div className="text-[11px] text-slate-500 font-mono mt-0.5">
            {plan.totalDistanceKm} km • {plan.transferCount === 0 ? 'Direct' : `${plan.transferCount} transfer`}
          </div>
        </div>
      </div>

      {/* Leg Badges Chain */}
      <div className="mb-2.5 p-2 rounded-xl bg-slate-50 border border-slate-200/80">
        <div className="flex items-center flex-wrap gap-1">
          {plan.summaryBadges.map((badge, idx) => (
            <Fragment key={idx}>
              <span
                className={`px-2 py-0.5 rounded-md text-[10px] font-semibold border flex items-center gap-1 ${getBadgeStyle(
                  badge.mode
                )}`}
              >
                <span>{badge.label}</span>
                {badge.farePKR > 0 && <span className="opacity-75">· Rs {badge.farePKR}</span>}
              </span>
              {idx < plan.summaryBadges.length - 1 && (
                <ArrowRight className="w-3 h-3 text-slate-400 flex-shrink-0" />
              )}
            </Fragment>
          ))}
        </div>
      </div>

      {/* Footer Actions */}
      <div className="flex items-center justify-between pt-1.5 border-t border-slate-100">
        <button
          type="button"
          onClick={(e) => {
            e.stopPropagation();
            setIsExpanded(!isExpanded);
          }}
          className="text-xs text-slate-600 hover:text-slate-900 flex items-center gap-1 py-1 px-2 rounded-lg hover:bg-slate-100 transition cursor-pointer"
        >
          <Shuffle className="w-3 h-3 text-slate-400" />
          <span>{isExpanded ? 'Hide Steps' : `${plan.legs.length} Step${plan.legs.length > 1 ? 's' : ''}`}</span>
          {isExpanded ? <ChevronUp className="w-3 h-3" /> : <ChevronDown className="w-3 h-3" />}
        </button>

        <button
          type="button"
          onClick={(e) => {
            e.stopPropagation();
            onStartNavigation(plan);
          }}
          className="flex items-center gap-1.5 px-3.5 py-1.5 rounded-xl text-xs font-semibold bg-blue-600 hover:bg-blue-700 text-white transition cursor-pointer shadow-xs"
        >
          <Navigation className="w-3 h-3 fill-current" />
          <span>Start</span>
        </button>
      </div>

      {/* Expanded Step-by-Step Drilldown */}
      {isExpanded && (
        <div className="mt-2.5 pt-2.5 border-t border-slate-100 space-y-2">
          {plan.legs.map((leg, lIdx) => (
            <div
              key={lIdx}
              className="p-2.5 rounded-xl bg-slate-50 border border-slate-200 text-xs space-y-1"
            >
              <div className="flex items-center justify-between">
                <span className={`px-2 py-0.5 rounded-md text-[10px] font-bold border ${getBadgeStyle(leg.mode)}`}>
                  {leg.routeCode || leg.mode}
                </span>
                <span className="text-slate-600 font-mono text-[11px]">
                  {leg.durationMinutes} min {leg.farePKR > 0 ? `• Rs ${leg.farePKR}` : '• Free'}
                </span>
              </div>
              <div className="text-slate-800 font-medium leading-relaxed text-xs">
                {leg.instruction}
              </div>
              {leg.intermediateStops.length > 0 && (
                <div className="mt-1 pl-2 border-l-2 border-slate-300 text-slate-500 text-[11px]">
                  <span className="font-semibold text-slate-700">
                    {leg.intermediateStops.length} intermediate stops:{' '}
                  </span>
                  <span>{leg.intermediateStops.map((s) => s.name).join(' → ')}</span>
                </div>
              )}
            </div>
          ))}
        </div>
      )}
    </div>
  );
};
