/* الخريطة: أنماط (ليلي/قمر صناعي/عادي) + طبقات البلديات والعملاء والمسارات + دبابيس العمال المتحركة + كاميرا المطاردة */
import { clamp, lerpAngle, angleDiff, hav, esc } from './util.js';
import { toFeatureCollection, labelPoints, wilayaBounds, state as geo } from './geo.js';

const GLYPHS = 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf';
const FONT = ['Noto Sans Regular'];
const FONT_B = ['Noto Sans Regular']; // OpenFreeMap يوفّر هذا الخط فقط
const EMPTY = { type: 'FeatureCollection', features: [] };

let map = null;
let ml = null;
let styleKind = 'night';
let lang = 'ar';
let readyRes;
export const ready = new Promise((r) => (readyRes = r));
const D = { communes: null, colors: {}, hidden: {}, heights: {}, extrude: false, labels: true, shops: EMPTY, trail: EMPTY, trailDone: EMPTY, stops: EMPTY, sales: EMPTY, route: EMPTY, routePassed: EMPTY, next: EMPTY, terrain: false, fx: true, b3d: true };
const cb = { worker: null, shop: null, commune: null, sale: null, userMove: null, styleError: null };
export const on = (k, f) => { cb[k] = f; };
export const getMap = () => map;

/* ---------- الأنماط ---------- */
const roadW = (m) => ['interpolate', ['exponential', 1.5], ['zoom'], 6, 0.3 * m, 10, 0.8 * m, 13, 2 * m, 16, 6 * m, 19, 22 * m];
const cls = (...c) => ['match', ['get', 'class'], c, true, false];

function nightStyle() {
  const nm = lang === 'fr' ? ['coalesce', ['get', 'name:latin'], ['get', 'name']] : ['coalesce', ['get', 'name:ar'], ['get', 'name']];
  const tr = (id, filter, paint, extra = {}) => ({ id, type: 'line', source: 'omt', 'source-layer': 'transportation', filter, layout: { 'line-cap': 'round', 'line-join': 'round' }, paint, ...extra });
  return {
    version: 8, name: 'dist-night', glyphs: GLYPHS,
    sources: { omt: { type: 'vector', url: 'https://tiles.openfreemap.org/planet', attribution: '© OpenStreetMap contributors · OpenFreeMap' } },
    layers: [
      { id: 'bg', type: 'background', paint: { 'background-color': '#0A0612' } },
      { id: 'landcover', type: 'fill', source: 'omt', 'source-layer': 'landcover', paint: { 'fill-color': ['match', ['get', 'class'], 'wood', '#120c22', 'grass', '#110b1f', 'farmland', '#0f0a1b', '#0f0a1b'], 'fill-opacity': 0.95 } },
      { id: 'landuse', type: 'fill', source: 'omt', 'source-layer': 'landuse', filter: cls('residential', 'suburb', 'neighbourhood', 'commercial', 'industrial', 'retail'), paint: { 'fill-color': ['match', ['get', 'class'], 'industrial', '#120d20', 'commercial', '#18102c', 'retail', '#18102c', '#150f27'], 'fill-opacity': 0.9 } },
      { id: 'park', type: 'fill', source: 'omt', 'source-layer': 'park', paint: { 'fill-color': '#180f2e', 'fill-opacity': 0.8 } },
      { id: 'water', type: 'fill', source: 'omt', 'source-layer': 'water', paint: { 'fill-color': '#060716' } },
      { id: 'waterway', type: 'line', source: 'omt', 'source-layer': 'waterway', paint: { 'line-color': '#0c1030', 'line-width': ['interpolate', ['linear'], ['zoom'], 8, 0.4, 16, 3] } },
      { id: 'admin', type: 'line', source: 'omt', 'source-layer': 'boundary', filter: ['<=', ['get', 'admin_level'], 4], paint: { 'line-color': '#7C3AED', 'line-opacity': 0.45, 'line-width': 1.2, 'line-dasharray': [4, 3] } },
      tr('r-glow', cls('motorway', 'trunk', 'primary'), { 'line-color': '#7C3AED', 'line-opacity': 0.4, 'line-blur': 5, 'line-width': roadW(2.6) }, { minzoom: 8 }),
      tr('r-minor', cls('minor', 'service', 'track'), { 'line-color': '#2a2048', 'line-width': roadW(0.55) }, { minzoom: 12 }),
      tr('r-path', cls('path', 'pedestrian'), { 'line-color': '#241a40', 'line-width': 0.8, 'line-dasharray': [2, 2] }, { minzoom: 15 }),
      tr('r-tertiary', cls('tertiary'), { 'line-color': '#3b2d66', 'line-width': roadW(0.8) }, { minzoom: 9 }),
      tr('r-secondary', cls('secondary'), { 'line-color': '#4d3a8a', 'line-width': roadW(0.95) }, { minzoom: 8 }),
      tr('r-primary', cls('primary'), { 'line-color': '#6d4fc4', 'line-width': roadW(1.1) }),
      tr('r-trunk', cls('trunk'), { 'line-color': '#8b6cf0', 'line-width': roadW(1.25) }),
      tr('r-motorway', cls('motorway'), { 'line-color': '#a78bfa', 'line-width': roadW(1.35) }),
      { id: 'b-flat', type: 'fill', source: 'omt', 'source-layer': 'building', minzoom: 13, maxzoom: 15, paint: { 'fill-color': '#1d1436', 'fill-opacity': 0.9 } },
      { id: 'b-3d', type: 'fill-extrusion', source: 'omt', 'source-layer': 'building', minzoom: 14, paint: { 'fill-extrusion-color': ['interpolate', ['linear'], ['coalesce', ['get', 'render_height'], 8], 0, '#241a40', 40, '#34265f', 120, '#4a3785'], 'fill-extrusion-height': ['interpolate', ['linear'], ['zoom'], 14, 0, 15.6, ['coalesce', ['get', 'render_height'], 8]], 'fill-extrusion-base': ['interpolate', ['linear'], ['zoom'], 14, 0, 15.6, ['coalesce', ['get', 'render_min_height'], 0]], 'fill-extrusion-opacity': 0.9 } },
      { id: 'l-road', type: 'symbol', source: 'omt', 'source-layer': 'transportation_name', minzoom: 14, layout: { 'symbol-placement': 'line', 'text-field': nm, 'text-font': FONT, 'text-size': 11, 'text-letter-spacing': 0.02 }, paint: { 'text-color': '#8f81be', 'text-halo-color': '#0A0612', 'text-halo-width': 1.6 } },
      { id: 'l-place', type: 'symbol', source: 'omt', 'source-layer': 'place', filter: cls('city', 'town', 'village', 'suburb', 'hamlet'), layout: { 'text-field': nm, 'text-font': FONT_B, 'text-size': ['match', ['get', 'class'], 'city', 16, 'town', 14, 12], 'text-max-width': 8 }, paint: { 'text-color': '#C4B5FD', 'text-halo-color': '#0A0612', 'text-halo-width': 1.8 } },
    ],
  };
}
const rasterStyle = (tiles, attr, paint) => ({
  version: 8, glyphs: GLYPHS,
  sources: { r: { type: 'raster', tiles, tileSize: 256, maxzoom: 19, attribution: attr } },
  layers: [{ id: 'bg', type: 'background', paint: { 'background-color': '#0A0612' } }, { id: 'r', type: 'raster', source: 'r', paint }],
});
const STYLES = {
  night: () => nightStyle(),
  osm: () => rasterStyle(['https://tile.openstreetmap.org/{z}/{x}/{y}.png'], '© OpenStreetMap contributors', { 'raster-saturation': -0.85, 'raster-brightness-max': 0.42, 'raster-contrast': 0.25, 'raster-hue-rotate': 255 }),
  sat: () => rasterStyle(['https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'], 'Esri World Imagery', { 'raster-brightness-max': 0.85 }),
};

/* ---------- التهيئة ---------- */
export function init(el, maplibre, opts = {}) {
  ml = maplibre;
  styleKind = opts.style || 'night';
  lang = opts.lang || 'ar';
  const native = !!(window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform());
  const rtl = native ? new URL('vendor/mapbox-gl-rtl-text.js', location.href).href : 'https://unpkg.com/@mapbox/mapbox-gl-rtl-text@0.2.3/mapbox-gl-rtl-text.js';
  try { ml.setRTLTextPlugin(rtl, true); } catch (e) { /* الحروف العربية قد تظهر منفصلة */ }
  map = new ml.Map({
    container: el, style: STYLES[styleKind](), center: opts.center || [2.83, 36.47], zoom: opts.zoom || 9.4, pitch: opts.pitch || 0, bearing: 0,
    attributionControl: false, maxPitch: 75, fadeDuration: 150, antialias: true, pitchWithRotate: true,
  });
  map.addControl(new ml.AttributionControl({ compact: true }), 'bottom-left');
  map.on('style.load', install);
  map.on('error', onError);
  map.on('dragstart', (e) => { if (e.originalEvent && cb.userMove) cb.userMove(); });
  map.on('rotate', refreshCones);
  map.on('pitch', () => el.classList.toggle('pitched', map.getPitch() > 40));
  for (const [layer, key, prop] of [['shops-circle', 'shop', 'id'], ['communes-fill', 'commune', 'id'], ['sales-pin', 'sale', 'id']]) {
    map.on('click', layer, (e) => { const f = e.features && e.features[0]; if (f && cb[key] && !e._handled) { if (key === 'commune' && map.queryRenderedFeatures(e.point, { layers: ['shops-circle'] }).length) return; cb[key](f.properties[prop], f.properties, e.lngLat); } });
    map.on('mouseenter', layer, () => (map.getCanvas().style.cursor = 'pointer'));
    map.on('mouseleave', layer, () => (map.getCanvas().style.cursor = ''));
  }
  requestAnimationFrame(loop);
  return map;
}

let errCount = 0;
function onError(e) {
  const msg = (e && e.error && e.error.message) || '';
  if (/glyph|font|sprite/i.test(msg)) return;
  if (e.sourceId === 'omt' && styleKind === 'night') { errCount++; if (errCount === 4 && cb.styleError) cb.styleError('night'); }
}

function install() {
  if (!map.hasImage || !map.hasImage('chev')) addChevron();
  const src = (id, data, extra = {}) => { if (!map.getSource(id)) map.addSource(id, { type: 'geojson', data, ...extra }); };
  src('communes', D.communes || EMPTY, { promoteId: 'id' }); src('commune-labels', EMPTY); src('shops', D.shops);
  src('trail', D.trail); src('trail-done', D.trailDone); src('stops', D.stops); src('sales', D.sales);
  src('route', D.route, { lineMetrics: true }); src('route-passed', D.routePassed); src('next', D.next);
  const L = (l) => { if (!map.getLayer(l.id)) map.addLayer(l); };
  L({ id: 'communes-ext', type: 'fill-extrusion', source: 'communes', layout: { visibility: D.extrude ? 'visible' : 'none' }, paint: { 'fill-extrusion-color': ['get', 'color'], 'fill-extrusion-height': ['get', 'h'], 'fill-extrusion-opacity': 0.55 } });
  L({ id: 'communes-fill', type: 'fill', source: 'communes', layout: {}, paint: { 'fill-color': ['get', 'color'], 'fill-opacity': ['case', ['boolean', ['feature-state', 'hl'], false], 0.34, D.extrude ? 0.05 : 0.15] } });
  L({ id: 'communes-line', type: 'line', source: 'communes', paint: { 'line-color': ['get', 'color'], 'line-width': ['interpolate', ['linear'], ['zoom'], 8, 1, 14, 2.2], 'line-opacity': 0.9 } });
  L({ id: 'communes-label', type: 'symbol', source: 'commune-labels', maxzoom: 13.2, layout: { 'text-field': ['get', 'name'], 'text-font': FONT_B, 'text-size': ['interpolate', ['linear'], ['zoom'], 8, 11, 12, 15], 'text-allow-overlap': false, visibility: D.labels ? 'visible' : 'none' }, paint: { 'text-color': ['get', 'color'], 'text-halo-color': '#0A0612', 'text-halo-width': 2 } });
  L({ id: 'trail-casing', type: 'line', source: 'trail', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': '#0A0612', 'line-width': ['interpolate', ['linear'], ['zoom'], 10, 3, 17, 9], 'line-opacity': 0.85 } });
  L({ id: 'trail-line', type: 'line', source: 'trail', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': ['interpolate', ['linear'], ['get', 's'], 0, '#6B5F8A', 6, '#A78BFA', 28, '#C084FC', 48, '#F472B6'], 'line-width': ['interpolate', ['linear'], ['zoom'], 10, 1.6, 17, 5], 'line-opacity': ['case', ['boolean', ['get', 'dim'], false], 0.3, 0.95] } });
  L({ id: 'done-glow', type: 'line', source: 'trail-done', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': '#C084FC', 'line-width': ['interpolate', ['linear'], ['zoom'], 10, 5, 17, 16], 'line-blur': 6, 'line-opacity': 0.55 } });
  L({ id: 'done-line', type: 'line', source: 'trail-done', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': '#F4F0FF', 'line-width': ['interpolate', ['linear'], ['zoom'], 10, 1.8, 17, 5] } });
  L({ id: 'route-passed', type: 'line', source: 'route-passed', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': '#4b3a7a', 'line-width': ['interpolate', ['linear'], ['zoom'], 10, 3, 18, 12], 'line-opacity': 0.8 } });
  L({ id: 'route-casing', type: 'line', source: 'route', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': '#0A0612', 'line-width': ['interpolate', ['linear'], ['zoom'], 10, 7, 18, 26], 'line-opacity': 0.9 } });
  L({ id: 'route-glow', type: 'line', source: 'route', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': '#A855F7', 'line-width': ['interpolate', ['linear'], ['zoom'], 10, 9, 18, 34], 'line-blur': ['interpolate', ['linear'], ['zoom'], 10, 4, 18, 12], 'line-opacity': 0.65 } });
  L({ id: 'route-line', type: 'line', source: 'route', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': '#D8B4FE', 'line-width': ['interpolate', ['linear'], ['zoom'], 10, 4, 18, 15] } });
  L({ id: 'route-core', type: 'line', source: 'route', layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': '#FFFFFF', 'line-width': ['interpolate', ['linear'], ['zoom'], 10, 1.2, 18, 4], 'line-opacity': 0.9 } });
  L({ id: 'route-chev', type: 'symbol', source: 'route', layout: { 'symbol-placement': 'line', 'symbol-spacing': 52, 'icon-image': 'chev', 'icon-size': ['interpolate', ['linear'], ['zoom'], 12, 0.35, 18, 0.9], 'icon-allow-overlap': true, 'icon-ignore-placement': true, 'icon-rotation-alignment': 'map', 'icon-pitch-alignment': 'map' }, paint: { 'icon-opacity': 0.95 } });
  L({ id: 'next-line', type: 'line', source: 'next', layout: { 'line-cap': 'round' }, paint: { 'line-color': '#F4F0FF', 'line-width': 2, 'line-dasharray': [1.5, 2.5], 'line-opacity': 0.75 } });
  L({ id: 'stops-circle', type: 'circle', source: 'stops', paint: { 'circle-radius': ['interpolate', ['linear'], ['zoom'], 10, 4, 17, 11], 'circle-color': '#1B1330', 'circle-stroke-color': '#F59E0B', 'circle-stroke-width': 2 } });
  L({ id: 'stops-label', type: 'symbol', source: 'stops', minzoom: 12, layout: { 'text-field': ['get', 'label'], 'text-font': FONT_B, 'text-size': 11, 'text-offset': [0, 1.5], 'text-allow-overlap': false }, paint: { 'text-color': '#FCD34D', 'text-halo-color': '#0A0612', 'text-halo-width': 1.8 } });
  L({ id: 'sales-pin', type: 'circle', source: 'sales', paint: { 'circle-radius': ['interpolate', ['linear'], ['zoom'], 10, 5, 17, 12], 'circle-color': '#34D399', 'circle-stroke-color': '#0A0612', 'circle-stroke-width': 2 } });
  L({ id: 'sales-label', type: 'symbol', source: 'sales', minzoom: 13, layout: { 'text-field': ['get', 'label'], 'text-font': FONT_B, 'text-size': 11, 'text-offset': [0, -1.6], 'text-allow-overlap': false }, paint: { 'text-color': '#6EE7B7', 'text-halo-color': '#0A0612', 'text-halo-width': 1.8 } });
  L({ id: 'shops-circle', type: 'circle', source: 'shops', paint: { 'circle-radius': ['interpolate', ['linear'], ['zoom'], 9, 2.5, 13, 5, 17, 9], 'circle-color': ['get', 'c'], 'circle-stroke-color': '#F4F0FF', 'circle-stroke-width': ['interpolate', ['linear'], ['zoom'], 9, 0.5, 15, 1.6], 'circle-opacity': 0.95 } });
  L({ id: 'shops-label', type: 'symbol', source: 'shops', minzoom: 14, layout: { 'text-field': ['get', 'name'], 'text-font': FONT, 'text-size': 11.5, 'text-offset': [0, 1.3], 'text-anchor': 'top', 'text-optional': true }, paint: { 'text-color': '#F4F0FF', 'text-halo-color': '#0A0612', 'text-halo-width': 1.8 } });
  applyTerrain();
  setBuildings(D.b3d);
  if (map.getSource('commune-labels')) map.getSource('commune-labels').setData(geo.list.length ? labelPoints(D.colors) : EMPTY);
  readyRes(map);
}

function addChevron() {
  const c = document.createElement('canvas');
  c.width = c.height = 48;
  const x = c.getContext('2d');
  x.lineWidth = 7; x.lineCap = 'round'; x.lineJoin = 'round';
  x.strokeStyle = '#0A0612'; x.beginPath(); x.moveTo(15, 10); x.lineTo(33, 24); x.lineTo(15, 38); x.stroke();
  x.lineWidth = 4; x.strokeStyle = '#FFFFFF'; x.beginPath(); x.moveTo(15, 10); x.lineTo(33, 24); x.lineTo(15, 38); x.stroke();
  map.addImage('chev', x.getImageData(0, 0, 48, 48), { pixelRatio: 2 });
}

/* ---------- ضبط الأنماط والخيارات ---------- */
export function setStyleKind(k) { if (k === styleKind || !STYLES[k]) return; styleKind = k; errCount = 0; map.setStyle(STYLES[k](), { diff: false }); }
export function setLang(l) { if (l === lang) return; lang = l; if (styleKind === 'night') map.setStyle(STYLES.night(), { diff: false }); }
export const getStyleKind = () => styleKind;
export function setBuildings(on) { D.b3d = on; if (map && map.getLayer('b-3d')) { map.setLayoutProperty('b-3d', 'visibility', on ? 'visible' : 'none'); } }
export function setFx(on) { D.fx = on; if (!on && map && map.getLayer('route-chev')) map.setLayoutProperty('route-chev', 'visibility', 'visible'); }
function applyTerrain() {
  if (!map) return;
  try {
    if (D.terrain) {
      if (!map.getSource('dem')) map.addSource('dem', { type: 'raster-dem', tiles: ['https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'], tileSize: 256, maxzoom: 14, encoding: 'terrarium', attribution: 'Terrain: Mapzen / AWS' });
      map.setTerrain({ source: 'dem', exaggeration: 1.35 });
    } else if (map.getTerrain && map.getTerrain()) map.setTerrain(null);
  } catch (e) { /* الارتفاعات اختيارية */ }
}
export function setTerrain(on) { D.terrain = on; applyTerrain(); }

/* ---------- بيانات الطبقات ---------- */
const setData = (id, data) => { const s = map && map.getSource(id); if (s) s.setData(data); };
export function setCommunes({ colors = {}, hidden = {}, heights = {}, extrude = false, labels = true } = {}) {
  D.colors = colors; D.hidden = hidden; D.heights = heights; D.extrude = extrude; D.labels = labels;
  const fc = toFeatureCollection(colors, heights);
  fc.features = fc.features.filter((f) => !hidden[f.properties.id]);
  D.communes = fc;
  setData('communes', fc);
  const lp = labelPoints(colors); lp.features = lp.features.filter((f) => !hidden[f.properties.id]);
  setData('commune-labels', lp);
  if (map.getLayer('communes-ext')) {
    map.setLayoutProperty('communes-ext', 'visibility', extrude ? 'visible' : 'none');
    map.setLayoutProperty('communes-label', 'visibility', labels ? 'visible' : 'none');
    map.setPaintProperty('communes-fill', 'fill-opacity', ['case', ['boolean', ['feature-state', 'hl'], false], 0.34, extrude ? 0.05 : 0.15]);
  }
}
let hlId = null;
export function highlightCommune(id) {
  if (!map || !map.getSource('communes')) return;
  try {
    if (hlId != null) map.setFeatureState({ source: 'communes', id: hlId }, { hl: false });
    hlId = id || null;
    if (hlId != null) map.setFeatureState({ source: 'communes', id: hlId }, { hl: true });
  } catch (e) { /* قد لا تكون الطبقة جاهزة بعد */ }
}
export function setShops(list) {
  D.shops = { type: 'FeatureCollection', features: list.map((s) => ({ type: 'Feature', properties: { id: s.id, name: s.name, c: s.c || '#9d8ccf' }, geometry: { type: 'Point', coordinates: [s.lng, s.lat] } })) };
  setData('shops', D.shops);
}
export function setShopsVisible(v) { if (map && map.getLayer('shops-circle')) for (const id of ['shops-circle', 'shops-label']) map.setLayoutProperty(id, 'visibility', v ? 'visible' : 'none'); }

const speedSeg = (pts) => {
  const feats = [];
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1], b = pts[i];
    if (b[0] - a[0] > 600 || hav({ lat: a[1], lng: a[2] }, { lat: b[1], lng: b[2] }) > 2500) continue;
    feats.push({ type: 'Feature', properties: { s: b[3] || 0 }, geometry: { type: 'LineString', coordinates: [[a[2], a[1]], [b[2], b[1]]] } });
  }
  return { type: 'FeatureCollection', features: feats };
};
/** مسار العامل الملوّن بالسرعة. dim=true لتخفيته (أثناء إعادة التشغيل) */
export function setTrail(pts, { dim = false } = {}) {
  const fc = pts && pts.length > 1 ? speedSeg(pts) : EMPTY;
  if (dim) fc.features.forEach((f) => (f.properties.dim = true));
  D.trail = fc; setData('trail', fc);
}
export function setTrailDone(pts) {
  const coords = (pts || []).map((p) => [p[2], p[1]]);
  D.trailDone = coords.length > 1 ? { type: 'FeatureCollection', features: [{ type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: coords } }] } : EMPTY;
  setData('trail-done', D.trailDone);
}
export function setStops(stops) {
  D.stops = { type: 'FeatureCollection', features: (stops || []).map((s, i) => ({ type: 'Feature', properties: { label: Math.max(1, Math.round(s.dur / 60)) + ' د', n: i + 1 }, geometry: { type: 'Point', coordinates: [s.lng, s.lat] } })) };
  setData('stops', D.stops);
}
export function setSalePins(list) {
  D.sales = { type: 'FeatureCollection', features: (list || []).map((s) => ({ type: 'Feature', properties: { id: s.id, label: s.label }, geometry: { type: 'Point', coordinates: [s.lng, s.lat] } })) };
  setData('sales', D.sales);
}
export function setRoute(coords) {
  D.route = coords && coords.length > 1 ? { type: 'FeatureCollection', features: [{ type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: coords } }] } : EMPTY;
  setData('route', D.route);
  if (!coords) { D.routePassed = EMPTY; setData('route-passed', EMPTY); }
}
export function setRoutePassed(coords) {
  D.routePassed = coords && coords.length > 1 ? { type: 'FeatureCollection', features: [{ type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: coords } }] } : EMPTY;
  setData('route-passed', D.routePassed);
}
export function setNextLine(a, b) {
  D.next = a && b ? { type: 'FeatureCollection', features: [{ type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: [[a.lng, a.lat], [b.lng, b.lat]] } }] } : EMPTY;
  setData('next', D.next);
}
export function clearOverlays() { setTrail(null); setTrailDone(null); setStops([]); setSalePins([]); setRoute(null); setNextLine(null); }

/* ---------- دبابيس العمال ---------- */
const markers = new Map(); // id -> {m, el, cur:{lat,lng,heading}, tgt:{...}, info}
let camFollow = null;
const cam = { id: null, pitch: 62, zoom: 17.2, heading: 0, z: 17.2, active: false, speedZoom: true, lastUser: 0 };

function makeEl(w) {
  const el = document.createElement('div');
  el.className = 'wk';
  el.innerHTML = '<i class="wk-cone"></i><span class="wk-pulse"></span><b class="wk-dot"></b><em class="wk-tag"></em>';
  el.addEventListener('click', (e) => { e.stopPropagation(); if (cb.worker) cb.worker(w.id); });
  return el;
}
function paintEl(o, w) {
  const el = o.el;
  el.style.setProperty('--c', w.color);
  el.className = 'wk ' + (w.stale ? 'stale' : w.moving ? 'moving' : 'live') + (cam.id === w.id ? ' followed' : '');
  el.querySelector('.wk-dot').textContent = w.n;
  el.querySelector('.wk-tag').textContent = w.tag || w.name;
  o.info = w;
}
export function setWorkers(list) {
  if (!map) return;
  const ids = new Set(list.map((w) => w.id));
  for (const [id, o] of markers) if (!ids.has(id)) { o.m.remove(); markers.delete(id); }
  for (const w of list) {
    if (w.lat == null) { const o = markers.get(w.id); if (o) { o.m.remove(); markers.delete(w.id); } continue; }
    let o = markers.get(w.id);
    if (!o) {
      const el = makeEl(w);
      const m = new ml.Marker({ element: el, anchor: 'center' }).setLngLat([w.lng, w.lat]).addTo(map);
      o = { m, el, cur: { lat: w.lat, lng: w.lng, heading: w.heading || 0 }, tgt: null, info: w };
      markers.set(w.id, o);
    }
    o.tgt = { lat: w.lat, lng: w.lng, heading: w.heading != null ? w.heading : o.cur.heading, speed: w.speed || 0 };
    paintEl(o, w);
  }
  refreshCones();
}
export function moveWorker(id, fix) {
  const o = markers.get(id);
  if (!o) return;
  o.tgt = { lat: fix.lat, lng: fix.lng, heading: fix.heading != null ? fix.heading : o.cur.heading, speed: fix.speed || 0 };
}
export const workerPos = (id) => { const o = markers.get(id); return o ? { ...o.cur, speed: o.tgt ? o.tgt.speed : 0 } : null; };
function refreshCones() {
  if (!map) return;
  const b = map.getBearing();
  for (const o of markers.values()) o.el.querySelector('.wk-cone').style.transform = `rotate(${(o.cur.heading || 0) - b}deg)`;
}

/* ---------- كاميرا المطاردة (على طراز الألعاب) ---------- */
export function follow(id, { pitch = 62, zoom = 17.2, speedZoom = true } = {}) {
  cam.id = id; cam.pitch = pitch; cam.zoom = zoom; cam.speedZoom = speedZoom; cam.active = !!id; cam.z = map.getZoom();
  const o = id && markers.get(id);
  cam.heading = o ? o.cur.heading || 0 : map.getBearing();
  for (const [wid, m] of markers) m.el.classList.toggle('followed', wid === id);
  if (!id) map.easeTo({ pitch: Math.min(map.getPitch(), 50), padding: { top: 0, bottom: 0, left: 0, right: 0 }, duration: 600 });
}
export const following = () => (cam.active ? cam.id : null);
export function setCamPitch(p) { cam.pitch = p; }
export function setCamZoom(z) { cam.zoom = z; }

let lastT = 0;
function loop(t) {
  requestAnimationFrame(loop);
  const dt = Math.min(0.1, (t - lastT) / 1000 || 0.016);
  lastT = t;
  if (!map) return;
  const k = 1 - Math.exp(-dt / 0.45);
  for (const o of markers.values()) {
    if (!o.tgt) continue;
    const dLat = o.tgt.lat - o.cur.lat, dLng = o.tgt.lng - o.cur.lng;
    if (Math.abs(dLat) > 1e-8 || Math.abs(dLng) > 1e-8) {
      // قفزة كبيرة: انتقال مباشر
      if (Math.abs(dLat) > 0.02 || Math.abs(dLng) > 0.02) { o.cur.lat = o.tgt.lat; o.cur.lng = o.tgt.lng; } else { o.cur.lat += dLat * k; o.cur.lng += dLng * k; }
      o.m.setLngLat([o.cur.lng, o.cur.lat]);
    }
    if (o.tgt.heading != null && Math.abs(angleDiff(o.cur.heading, o.tgt.heading)) > 0.2) {
      o.cur.heading = lerpAngle(o.cur.heading, o.tgt.heading, 1 - Math.exp(-dt / 0.6));
      o.el.querySelector('.wk-cone').style.transform = `rotate(${o.cur.heading - map.getBearing()}deg)`;
    }
  }
  if (cam.active && cam.id) {
    const o = markers.get(cam.id);
    if (o) {
      cam.heading = lerpAngle(cam.heading, o.cur.heading || 0, 1 - Math.exp(-dt / 0.9));
      const kmh = (o.tgt ? o.tgt.speed : 0) * 3.6;
      const zt = cam.zoom - (cam.speedZoom ? clamp(kmh / 70, 0, 1) * 1.2 : 0);
      cam.z += (zt - cam.z) * (1 - Math.exp(-dt / 1.2));
      const h = map.getContainer().clientHeight;
      map.jumpTo({ center: [o.cur.lng, o.cur.lat], bearing: cam.heading, pitch: cam.pitch, zoom: cam.z, padding: { top: h * 0.5, bottom: 0, left: 0, right: 0 } });
    }
  }
}

/* ---------- حركات الكاميرا العامة ---------- */
export function fit(bounds, padding = 60, maxZoom = 16) {
  if (!bounds) return;
  cam.active = false;
  map.fitBounds(bounds, { padding, maxZoom, duration: 800, pitch: 0, bearing: 0 });
}
export function fitPoints(pts, padding = 70) {
  if (!pts.length) return;
  let w = 180, s = 90, e = -180, n = -90;
  for (const p of pts) { w = Math.min(w, p.lng); e = Math.max(e, p.lng); s = Math.min(s, p.lat); n = Math.max(n, p.lat); }
  if (w === e && s === n) { flyTo(s, w, 16); return; }
  fit([[w, s], [e, n]], padding);
}
export function fitWilaya() { fit(wilayaBounds() || [[2.4, 36.3], [3.3, 36.8]], 40); }
export function flyTo(lat, lng, zoom = 15.5, pitch) {
  cam.active = false;
  map.flyTo({ center: [lng, lat], zoom, pitch: pitch != null ? pitch : map.getPitch(), duration: 900, essential: true, padding: { top: 0, bottom: 0, left: 0, right: 0 } });
}
export function resize() { if (map) map.resize(); }
export function setPadding(p) { if (map) map.setPadding(p); }
export const center = () => { const c = map.getCenter(); return { lat: c.lat, lng: c.lng }; };

/* موقعي الحالي */
let me = null;
export function setMe(p) {
  if (!p) { if (me) { me.remove(); me = null; } return; }
  if (!me) { const el = document.createElement('div'); el.className = 'me'; el.innerHTML = '<i></i><b></b>'; me = new ml.Marker({ element: el }).setLngLat([p.lng, p.lat]).addTo(map); }
  me.setLngLat([p.lng, p.lat]);
}
export { esc };
