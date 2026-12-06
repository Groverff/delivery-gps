/* مسار التوصيل — التطبيق الرئيسي */
(function () {
  'use strict';
  const U = window.DGPS;
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const esc = U.esc;
  const CUR = 'دج';

  /* ================= إشعارات صغيرة ================= */
  let toastT;
  function toast(msg, ms = 2800) {
    const t = $('#toast');
    t.textContent = msg;
    t.classList.add('on');
    clearTimeout(toastT);
    toastT = setTimeout(() => t.classList.remove('on'), ms);
  }

  /* ================= الحالة والتخزين ================= */
  const KEY = 'dgps.v1';
  const VIEW_KEY = 'dgps.view';
  const uid = () => Math.random().toString(36).slice(2, 9);

  function fresh() {
    return {
      v: 1,
      shops: [],
      products: [
        { id: 'p1', name: 'ماء', emoji: '💧', unit: 'كرتون', vol: 1 },
        { id: 'p2', name: 'مشروبات', emoji: '🥤', unit: 'صندوق', vol: 1 },
        { id: 'p3', name: 'حليب', emoji: '🥛', unit: 'علبة', vol: 0.5 },
      ],
      days: {},
      today: U.dateStr(new Date()),
      route: [],
      settings: { radius: 60, voice: true, style: 'streets' },
    };
  }
  function load() {
    try {
      const raw = localStorage.getItem(KEY);
      if (raw) {
        const s = JSON.parse(raw);
        const f = fresh();
        return Object.assign(f, s, { settings: Object.assign(f.settings, s.settings || {}) });
      }
    } catch (e) {
      console.warn('load failed', e);
    }
    return fresh();
  }
  let state = load();
  let saveT;
  function flush() {
    clearTimeout(saveT);
    try {
      localStorage.setItem(KEY, JSON.stringify(state));
    } catch (e) {
      toast('⚠️ تعذّر الحفظ — صدّر نسخة احتياطية من تبويب التقرير');
    }
  }
  function save() {
    clearTimeout(saveT);
    saveT = setTimeout(flush, 300);
  }
  window.addEventListener('pagehide', flush);

  const newDay = () => ({ loaded: {}, orders: {}, events: [], track: [], dist: 0, started: null, ended: null, active: false });
  const day = (k = state.today) => state.days[k] || (state.days[k] = newDay());
  const prod = (id) => state.products.find((p) => p.id === id);
  const shopById = (id) => state.shops.find((s) => s.id === id);

  const orderOf = (shop, d = day()) => d.orders[shop.id] || shop.usual || {};
  function deliveredOf(shopId, d = day(), upTo = Infinity) {
    const m = {};
    for (const e of d.events) {
      if (e.shopId !== shopId || e.t > upTo) continue;
      for (const k in e.items) m[k] = (m[k] || 0) + e.items[k];
    }
    return m;
  }
  function deliveredAll(d = day(), upTo = Infinity) {
    const m = {};
    for (const e of d.events) {
      if (e.t > upTo) continue;
      for (const k in e.items) m[k] = (m[k] || 0) + e.items[k];
    }
    return m;
  }
  function ordersAll(d = day()) {
    const m = {};
    for (const s of state.shops) {
      const o = orderOf(s, d);
      for (const k in o) m[k] = (m[k] || 0) + (+o[k] || 0);
    }
    return m;
  }
  function remainingMap(d = day(), upTo = Infinity) {
    const del = deliveredAll(d, upTo);
    const m = {};
    for (const k in d.loaded) m[k] = U.round2((+d.loaded[k] || 0) - (del[k] || 0));
    return m;
  }
  function statusOf(shop, d = day(), upTo = Infinity) {
    const dt = U.sum(deliveredOf(shop.id, d, upTo));
    if (dt > 0) {
      const ot = U.sum(orderOf(shop, d));
      return ot > 0 && dt < ot ? 'partial' : 'done';
    }
    if (d.events.some((e) => e.shopId === shop.id && e.closed && e.t <= upTo)) return 'closed';
    return 'pending';
  }
  const STATUS_TXT = { pending: 'لم يُزَر', partial: 'تسليم جزئي', done: 'تم التسليم', closed: 'مغلق' };
  const money = (n) => Math.round(n || 0).toLocaleString('en-US') + ' ' + CUR;

  function itemsText(map) {
    const parts = Object.entries(map || {})
      .filter(([, q]) => q > 0)
      .map(([id, q]) => {
        const p = prod(id);
        return (p ? p.emoji : '📦') + ' ' + q;
      });
    return parts.length ? parts.join(' · ') : 'بدون طلبية';
  }

  /* ================= الخريطة ================= */
  const SAT_STYLE = {
    version: 8,
    sources: {
      sat: {
        type: 'raster',
        tiles: ['https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'],
        tileSize: 256,
        maxzoom: 19,
        attribution: 'Imagery © Esri',
      },
    },
    layers: [{ id: 'sat', type: 'raster', source: 'sat' }],
  };
  const OSM_STYLE = {
    version: 8,
    sources: {
      osm: { type: 'raster', tiles: ['https://tile.openstreetmap.org/{z}/{x}/{y}.png'], tileSize: 256, maxzoom: 19, attribution: '© OpenStreetMap' },
    },
    layers: [{ id: 'osm', type: 'raster', source: 'osm' }],
  };
  const styleFor = (k) => (k === 'sat' ? SAT_STYLE : k === 'osm' ? OSM_STYLE : 'https://tiles.openfreemap.org/styles/liberty');

  let map = null;
  let ready = false;
  let styleLoadedOnce = false;
  let hasSavedView = false;
  const EMPTY = { type: 'FeatureCollection', features: [] };
  const D = { cargo: EMPTY, route: EMPTY, track: EMPTY, replay: EMPTY };
  const lineFeat = (coords) => ({ type: 'FeatureCollection', features: coords.length > 1 ? [{ type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: coords } }] : [] });

  function loadView() {
    try {
      const v = JSON.parse(localStorage.getItem(VIEW_KEY));
      if (v && v.center) {
        hasSavedView = true;
        return v;
      }
    } catch (e) {
      /* لا شيء */
    }
    return { center: [3.0588, 36.7538], zoom: 11, pitch: 45, bearing: 0 };
  }
  function saveView() {
    if (!map) return;
    const c = map.getCenter();
    try {
      localStorage.setItem(VIEW_KEY, JSON.stringify({ center: [c.lng, c.lat], zoom: map.getZoom(), pitch: map.getPitch(), bearing: map.getBearing() }));
    } catch (e) {
      /* لا شيء */
    }
  }

  function initMap() {
    if (!window.maplibregl) {
      $('#fatal').classList.remove('hidden');
      renderAll();
      return;
    }
    const v = loadView();
    map = new maplibregl.Map({
      container: 'map',
      style: styleFor(state.settings.style),
      center: v.center,
      zoom: v.zoom,
      pitch: v.pitch,
      bearing: v.bearing,
      maxPitch: 80,
      attributionControl: false,
    });
    map.addControl(new maplibregl.AttributionControl({ compact: true }), 'top-right');
    map.on('style.load', () => {
      styleLoadedOnce = true;
      ensure3DBuildings();
      addOverlays();
    });
    map.on('load', () => {
      ready = true;
      updateZoomClass();
      renderAll();
      startGPS();
      if (!hasSavedView && state.shops.length) fitShops();
    });
    map.on('error', (e) => {
      // فشل تحميل النمط نفسه (وليس بلاطة): ننتقل لخريطة OSM العادية
      if (!styleLoadedOnce && !e.sourceId && !e.tile && state.settings.style === 'streets') {
        state.settings.style = 'osm';
        map.setStyle(OSM_STYLE, { diff: false });
        toast('تعذّر تحميل الخريطة ثلاثية الأبعاد — تم التبديل للخريطة العادية');
      }
    });
    map.on('moveend', saveView);
    map.on('zoom', updateZoomClass);
    map.on('pitchend', () => {
      $('#fab3d').textContent = map.getPitch() > 10 ? '2D' : '3D';
    });
    map.on('dragstart', (e) => {
      if (e.originalEvent) setFollow(false);
    });
    map.on('click', () => {
      if (sheetOpen) closeSheet();
      $('#searchBox').classList.add('hidden');
    });
  }

  function updateZoomClass() {
    if (!map) return;
    const z = map.getZoom();
    const el = $('#map');
    el.classList.toggle('z-low', z < 14.5);
    el.classList.toggle('z-vlow', z < 12.5);
  }

  function ensure3DBuildings() {
    try {
      const st = map.getStyle();
      if (!st || !st.layers || st.layers.some((l) => l.type === 'fill-extrusion')) return;
      const srcId = Object.keys(st.sources).find((k) => st.sources[k].type === 'vector');
      if (!srcId) return;
      const label = st.layers.find((l) => l.type === 'symbol' && l.layout && l.layout['text-field']);
      map.addLayer(
        {
          id: 'dgps-3d-buildings',
          type: 'fill-extrusion',
          source: srcId,
          'source-layer': 'building',
          minzoom: 14,
          paint: {
            'fill-extrusion-color': '#cfd8dc',
            'fill-extrusion-height': ['coalesce', ['get', 'render_height'], 8],
            'fill-extrusion-base': ['coalesce', ['get', 'render_min_height'], 0],
            'fill-extrusion-opacity': 0.8,
          },
        },
        label ? label.id : undefined
      );
    } catch (e) {
      console.warn('3d buildings skipped', e);
    }
  }

  function addOverlays() {
    for (const id of ['route', 'track', 'replay', 'cargo']) if (!map.getSource(id)) map.addSource(id, { type: 'geojson', data: D[id] });
    const lineLayout = { 'line-cap': 'round', 'line-join': 'round' };
    const add = (l) => {
      if (!map.getLayer(l.id)) map.addLayer(l);
    };
    add({ id: 'route-casing', type: 'line', source: 'route', layout: lineLayout, paint: { 'line-color': '#ffffff', 'line-width': 9, 'line-opacity': 0.9 } });
    add({ id: 'route-line', type: 'line', source: 'route', layout: lineLayout, paint: { 'line-color': '#2563eb', 'line-width': 5.5 } });
    add({ id: 'track-line', type: 'line', source: 'track', layout: lineLayout, paint: { 'line-color': '#f97316', 'line-width': 3.5, 'line-opacity': 0.85 } });
    add({ id: 'replay-line', type: 'line', source: 'replay', layout: lineLayout, paint: { 'line-color': '#a855f7', 'line-width': 5.5 } });
    add({
      id: 'cargo-ghost',
      type: 'fill-extrusion',
      source: 'cargo',
      filter: ['==', ['get', 'kind'], 'ordered'],
      paint: { 'fill-extrusion-color': '#94a3b8', 'fill-extrusion-opacity': 0.4, 'fill-extrusion-height': ['get', 'h'], 'fill-extrusion-base': 0 },
    });
    add({
      id: 'cargo-solid',
      type: 'fill-extrusion',
      source: 'cargo',
      filter: ['!=', ['get', 'kind'], 'ordered'],
      paint: { 'fill-extrusion-color': ['get', 'color'], 'fill-extrusion-opacity': 0.92, 'fill-extrusion-height': ['get', 'h'], 'fill-extrusion-base': 0 },
    });
    for (const id of ['route', 'track', 'replay', 'cargo']) setSrc(id);
  }
  function setSrc(id) {
    try {
      const s = map && map.getSource(id);
      if (s) s.setData(D[id]);
    } catch (e) {
      /* النمط لم يكتمل بعد */
    }
  }

  /* ---- أعمدة ثلاثية الأبعاد: حجم الطلبية / ما سُلِّم / ما تبقى في الشاحنة ---- */
  const H_PER_UNIT = 2.5; // متر ارتفاع لكل وحدة حجم
  const poly = (p, half, h, kind, color) => ({
    type: 'Feature',
    properties: { kind, h: Math.min(Math.max(h, 3), 300), color },
    geometry: { type: 'Polygon', coordinates: [U.square(p.lat, p.lng, half)] },
  });
  function buildCargo(d, upTo, truckPt) {
    const feats = [];
    for (const s of state.shops) {
      const ov = U.vol(orderOf(s, d), state.products);
      const dv = U.vol(deliveredOf(s.id, d, upTo), state.products);
      if (ov > 0) feats.push(poly(s, 7, ov * H_PER_UNIT, 'ordered', '#94a3b8'));
      if (dv > 0) feats.push(poly(s, 4.5, dv * H_PER_UNIT, 'delivered', statusOf(s, d, upTo) === 'done' ? '#16a34a' : '#f59e0b'));
    }
    if (truckPt) {
      const rv = U.vol(remainingMap(d, upTo), state.products);
      if (rv > 0) feats.push(poly(truckPt, 3, rv * H_PER_UNIT, 'truck', '#2563eb'));
    }
    return { type: 'FeatureCollection', features: feats };
  }
  function renderCargo() {
    if (replay.active) return;
    D.cargo = buildCargo(day(), Infinity, pos);
    setSrc('cargo');
  }
  function renderTrackLine() {
    D.track = lineFeat(day().track.map((p) => [p[2], p[1]]));
    setSrc('track');
  }

  /* ---- علامات المحلات ---- */
  const markers = new Map();
  function renderMarkers() {
    if (!ready) return;
    const ids = new Set(state.shops.map((s) => s.id));
    for (const [id, m] of markers)
      if (!ids.has(id)) {
        m.marker.remove();
        markers.delete(id);
      }
    const routeIdx = new Map(state.route.map((id, i) => [id, i + 1]));
    const nxt = nextStop();
    for (const s of state.shops) {
      let m = markers.get(s.id);
      const id = s.id;
      if (!m) {
        const el = document.createElement('div');
        el.addEventListener('click', (ev) => {
          ev.stopPropagation();
          openShop(id);
        });
        m = { el, marker: new maplibregl.Marker({ element: el, anchor: 'bottom' }).setLngLat([s.lng, s.lat]).addTo(map) };
        markers.set(id, m);
      } else {
        m.marker.setLngLat([s.lng, s.lat]);
      }
      const st = statusOf(s);
      const ot = U.sum(orderOf(s));
      const dt = U.sum(deliveredOf(s.id));
      const ri = routeIdx.get(s.id);
      const hit = m.el.classList.contains('hit') ? ' hit' : '';
      m.el.className = 'shop-marker st-' + st + (nxt && nxt.id === s.id ? ' next' : '') + hit;
      m.el.innerHTML =
        `<div class="lbl"><strong>${esc(s.name)}</strong><small>${ot || dt ? `📦 ${dt}/${ot}` : 'بدون طلبية'}</small></div>` +
        `<div class="pin"><span>🏪</span>${ot || dt ? `<b class="badge">${dt}/${ot}</b>` : ''}${ri && st === 'pending' ? `<b class="ord">${ri}</b>` : ''}</div>`;
    }
  }
  function pulseMarker(id) {
    const m = markers.get(id);
    if (!m) return;
    m.el.classList.add('hit');
    setTimeout(() => m.el.classList.remove('hit'), 2200);
  }
  function fitShops() {
    if (!map || !state.shops.length) return;
    const b = new maplibregl.LngLatBounds();
    state.shops.forEach((s) => b.extend([s.lng, s.lat]));
    if (pos) b.extend([pos.lng, pos.lat]);
    map.fitBounds(b, { padding: { top: 90, bottom: 200, left: 50, right: 50 }, maxZoom: 16, duration: 800 });
  }
  function flyToShop(id, zoom = 17) {
    const s = shopById(id);
    if (!s || !map) return;
    setFollow(false);
    map.flyTo({ center: [s.lng, s.lat], zoom: Math.max(map.getZoom(), zoom), pitch: Math.max(map.getPitch(), 50), duration: 900 });
  }

  /* ================= GPS ================= */
  let watchId = null;
  let pos = null;
  let truckMarker = null;
  let follow = false;
  let firstFix = true;
  let lastUi = 0;

  function startGPS() {
    if (!navigator.geolocation) {
      toast('هذا الجهاز لا يدعم GPS');
      return;
    }
    if (watchId != null) return;
    watchId = navigator.geolocation.watchPosition(onPos, onPosErr, { enableHighAccuracy: true, maximumAge: 1500, timeout: 25000 });
  }
  function onPosErr(e) {
    if (e.code === 1) toast('⚠️ فعّل إذن الموقع للتطبيق (إعدادات الهاتف أو المتصفح)', 5000);
    else if (e.code === 2) toast('تعذّر تحديد الموقع — تأكد من تشغيل GPS');
  }
  function onPos(p) {
    const c = p.coords;
    const cur = { lat: c.latitude, lng: c.longitude };
    let h = pos ? pos.heading : 0;
    if (c.heading != null && !isNaN(c.heading) && (c.speed || 0) > 1.2) h = c.heading;
    else if (pos && U.hav(pos, cur) > 6) h = U.bearing(pos, cur);
    pos = { lat: cur.lat, lng: cur.lng, heading: h, acc: c.accuracy, speed: c.speed || 0, t: p.timestamp || Date.now() };
    updateTruck();
    if (firstFix) {
      firstFix = false;
      if (map && ready && !hasSavedView && !state.shops.length) map.flyTo({ center: [pos.lng, pos.lat], zoom: 16, pitch: 55, duration: 1200 });
    }
    recordPoint();
    if (follow && !replay.active) followCamera();
    checkArrival();
    if (Date.now() - lastUi > 3000) {
      lastUi = Date.now();
      renderPeek();
      renderCargo();
    }
  }
  function updateTruck() {
    if (!ready || !pos || replay.active) return;
    if (!truckMarker) {
      const el = document.createElement('div');
      el.className = 'truck';
      el.innerHTML =
        '<div class="truck-ring"></div><svg viewBox="0 0 40 40"><path d="M20 3 L34 35 L20 28 L6 35 Z" fill="#2563eb" stroke="#fff" stroke-width="3" stroke-linejoin="round"/></svg>';
      truckMarker = new maplibregl.Marker({ element: el, rotationAlignment: 'map', pitchAlignment: 'map' }).setLngLat([pos.lng, pos.lat]).addTo(map);
    }
    truckMarker.setLngLat([pos.lng, pos.lat]).setRotation(pos.heading || 0);
  }
  function followCamera() {
    if (!pos || !map) return;
    map.easeTo({
      center: [pos.lng, pos.lat],
      bearing: pos.heading || 0,
      pitch: Math.max(map.getPitch(), 55),
      zoom: map.getZoom() < 15.5 ? 17 : map.getZoom(),
      offset: [0, 120],
      duration: 900,
      essential: true,
    });
  }
  function setFollow(on) {
    follow = on;
    $('#fabFollow').classList.toggle('on', on);
    if (on) {
      if (!pos) {
        toast('ننتظر إشارة GPS…');
        startGPS();
      } else followCamera();
    }
  }

  /* ---- تسجيل الرحلة ---- */
  function recordPoint() {
    const d = day();
    if (!d.active || !pos || pos.acc > 60) return;
    const last = d.track[d.track.length - 1];
    if (last) {
      const dist = U.hav({ lat: last[1], lng: last[2] }, pos);
      if (dist < 12) return;
      d.dist += dist;
    }
    d.track.push([pos.t, +pos.lat.toFixed(6), +pos.lng.toFixed(6)]);
    if (d.track.length > 20000) d.track.splice(0, 2000);
    save();
    renderTrackLine();
  }
  let wake = null;
  async function requestWake() {
    try {
      if ('wakeLock' in navigator && !wake) {
        wake = await navigator.wakeLock.request('screen');
        wake.addEventListener('release', () => (wake = null));
      }
    } catch (e) {
      /* غير مدعوم */
    }
  }
  function releaseWake() {
    try {
      wake && wake.release();
    } catch (e) {
      /* لا شيء */
    }
    wake = null;
  }
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') {
      if (day().active) requestWake();
    } else flush();
  });
  function toggleTrip() {
    const d = day();
    if (d.active) {
      d.active = false;
      d.ended = Date.now();
      releaseWake();
      toast('✅ انتهت الرحلة — ' + U.fmtDist(d.dist));
    } else {
      if (!d.started) d.started = Date.now();
      d.active = true;
      d.ended = null;
      requestWake();
      startGPS();
      toast(pos ? '▶️ بدأ تسجيل الرحلة (الشاشة تبقى مضاءة)' : '▶️ بدأ التسجيل — ننتظر إشارة GPS');
    }
    save();
    renderSheet();
  }

  /* ---- الوصول إلى محل ---- */
  const inside = new Set();
  let bannerT;
  function checkArrival() {
    if (!pos) return;
    const r = state.settings.radius;
    for (const s of state.shops) {
      const dist = U.hav(pos, s);
      if (dist <= r) {
        if (!inside.has(s.id)) {
          inside.add(s.id);
          if (statusOf(s) === 'pending') announceArrival(s);
        }
      } else if (dist > r * 2.5) inside.delete(s.id);
    }
  }
  function announceArrival(s) {
    const b = $('#arrivalBanner');
    b.innerHTML = `<span class="grow">📍 وصلت إلى ${esc(s.name)}</span><button class="btn sm" data-id="${s.id}">📦 تسليم</button>`;
    b.classList.remove('hidden');
    b.querySelector('button').onclick = () => {
      b.classList.add('hidden');
      openDelivery(s.id);
    };
    clearTimeout(bannerT);
    bannerT = setTimeout(() => b.classList.add('hidden'), 25000);
    try {
      navigator.vibrate && navigator.vibrate([200, 100, 200]);
    } catch (e) {
      /* لا شيء */
    }
    if (state.settings.voice && 'speechSynthesis' in window) {
      try {
        const u = new SpeechSynthesisUtterance('وصلت إلى ' + s.name);
        u.lang = 'ar';
        speechSynthesis.speak(u);
      } catch (e) {
        /* لا شيء */
      }
    }
  }

  /* ================= المسار ================= */
  let routeInfo = null;
  let routeReq = 0;
  const DWELL = 240; // ثوانٍ تقديرية لكل محل

  function pendingShops() {
    return state.shops.filter((s) => statusOf(s) === 'pending');
  }
  function nextStop() {
    const pend = pendingShops();
    if (!pend.length) return null;
    const inRoute = state.route.map(shopById).filter((s) => s && statusOf(s) === 'pending');
    if (inRoute.length) return inRoute[0];
    if (pos) return pend.slice().sort((a, b) => U.hav(pos, a) - U.hav(pos, b))[0];
    return pend[0];
  }
  async function planRoute(optimize) {
    const pend = pendingShops();
    if (!pend.length) {
      state.route = [];
      routeInfo = null;
      D.route = EMPTY;
      setSrc('route');
      save();
      renderAll();
      toast('لا توجد محلات متبقية 🎉');
      return;
    }
    if (optimize) {
      const start = pos || (map ? { lat: map.getCenter().lat, lng: map.getCenter().lng } : pend[0]);
      state.route = U.orderStops(start, pend.map((s) => ({ id: s.id, lat: s.lat, lng: s.lng })));
    } else {
      const keep = state.route.filter((id) => pend.some((s) => s.id === id));
      state.route = keep.concat(pend.filter((s) => !keep.includes(s.id)).map((s) => s.id));
    }
    save();
    renderMarkers();
    renderSheet();
    await fetchRoute();
  }
  async function fetchRoute() {
    const stops = state.route.map(shopById).filter((s) => s && statusOf(s) === 'pending');
    const req = ++routeReq;
    if (!stops.length) {
      routeInfo = null;
      D.route = EMPTY;
      setSrc('route');
      renderSheet();
      return;
    }
    const pts = (pos ? [pos] : []).concat(stops);
    const straight = lineFeat(pts.map((p) => [p.lng, p.lat]));
    let info;
    let geom = straight;
    if (pts.length >= 2) {
      try {
        const coords = pts.map((p) => p.lng.toFixed(6) + ',' + p.lat.toFixed(6)).join(';');
        const ctl = new AbortController();
        const to = setTimeout(() => ctl.abort(), 12000);
        const r = await fetch('https://router.project-osrm.org/route/v1/driving/' + coords + '?overview=full&geometries=geojson', { signal: ctl.signal });
        clearTimeout(to);
        const j = await r.json();
        if (j.code !== 'Ok' || !j.routes || !j.routes[0]) throw new Error('osrm ' + j.code);
        const rt = j.routes[0];
        geom = { type: 'FeatureCollection', features: [{ type: 'Feature', properties: {}, geometry: rt.geometry }] };
        info = { dist: rt.distance, dur: rt.duration, legs: rt.legs.map((l) => l.duration), approx: false };
      } catch (e) {
        let dist = 0;
        const legs = [];
        for (let i = 1; i < pts.length; i++) {
          const dd = U.hav(pts[i - 1], pts[i]) * 1.3;
          dist += dd;
          legs.push(dd / 8.3);
        }
        info = { dist, dur: dist / 8.3, legs, approx: true };
      }
    } else {
      info = { dist: 0, dur: 0, legs: [], approx: true };
    }
    if (req !== routeReq) return;
    info.hasStart = !!pos;
    routeInfo = info;
    D.route = geom;
    setSrc('route');
    renderSheet();
  }
  function moveStop(id, dir) {
    const i = state.route.indexOf(id);
    const j = i + dir;
    if (i < 0 || j < 0 || j >= state.route.length) return;
    [state.route[i], state.route[j]] = [state.route[j], state.route[i]];
    save();
    renderMarkers();
    renderSheet();
    clearTimeout(moveStop.t);
    moveStop.t = setTimeout(fetchRoute, 700);
  }
  function etaList() {
    // الزمن التراكمي (ثوانٍ) للوصول إلى كل محطة
    if (!routeInfo) return [];
    const out = [];
    let acc = 0;
    const stops = state.route.map(shopById).filter((s) => s && statusOf(s) === 'pending');
    for (let i = 0; i < stops.length; i++) {
      const legIdx = routeInfo.hasStart ? i : i - 1;
      if (legIdx >= 0) acc += routeInfo.legs[legIdx] || 0;
      out.push(acc);
      acc += DWELL;
    }
    return out;
  }
  const gmapsUrl = (s) => `https://www.google.com/maps/dir/?api=1&destination=${s.lat},${s.lng}&travelmode=driving`;
  const wazeUrl = (s) => `https://waze.com/ul?ll=${s.lat},${s.lng}&navigate=yes`;

  /* ================= اللوحة السفلية ================= */
  let tab = 'shops';
  let sheetOpen = false;
  let shopFilter = 'all';

  function openSheet() {
    sheetOpen = true;
    $('#sheet').classList.add('open');
    document.body.classList.add('sheet-open');
    renderBody();
  }
  function closeSheet() {
    sheetOpen = false;
    $('#sheet').classList.remove('open');
    document.body.classList.remove('sheet-open');
  }
  function setTab(t) {
    tab = t;
    renderTabs();
    renderBody();
  }
  function renderTabs() {
    $$('#tabs button').forEach((b) => b.classList.toggle('on', sheetOpen && b.dataset.tab === tab));
  }
  function renderSheet() {
    renderPeek();
    renderTabs();
    renderMini();
    if (sheetOpen) {
      const body = $('#sheetBody');
      const keep = body.scrollTop;
      renderBody();
      body.scrollTop = keep;
    }
  }
  function renderBody() {
    const fn = { shops: viewShops, stock: viewStock, route: viewRoute, report: viewReport }[tab];
    $('#sheetBody').innerHTML = fn();
  }
  function renderMini() {
    const d = day();
    const L = U.sum(d.loaded);
    const X = U.sum(deliveredAll(d));
    const rem = Math.max(0, U.round2(L - X));
    const done = state.shops.filter((s) => statusOf(s) !== 'pending').length;
    $('#miniText').textContent = L
      ? `🚚 المتبقي ${rem} من ${L} · 🏪 ${done}/${state.shops.length}`
      : state.shops.length
      ? '🚚 لم تُحمَّل الشاحنة بعد — اضغط هنا'
      : '🚚 مرحباً! ابدأ بإضافة محلاتك';
    const pct = L ? Math.round((rem / L) * 100) : 0;
    const bar = $('#miniBar');
    bar.style.width = pct + '%';
    bar.parentElement.classList.toggle('warn', L > 0 && pct < 20);
  }
  function renderPeek() {
    const el = $('#peek');
    if (!state.shops.length) {
      el.innerHTML = '<div class="peek-empty">👋 ابدأ بإضافة محلاتك: افتح تبويب <b>المحلات</b> ثم ➕</div>';
      return;
    }
    const n = nextStop();
    if (!n) {
      el.innerHTML = '<div class="peek-empty">🎉 تم المرور على كل المحلات اليوم</div>';
      return;
    }
    const dist = pos ? U.fmtDist(U.hav(pos, n)) : '—';
    el.innerHTML = `<div class="peek-card"><div class="grow"><small>المحل التالي</small><b>${esc(n.name)}</b><small>📏 ${dist} · ${itemsText(orderOf(n))}</small></div>
      <button class="btn sm" data-act="peekNav" data-id="${n.id}">🧭</button><button class="btn sm primary" data-act="peekDeliver" data-id="${n.id}">📦 تسليم</button></div>`;
  }

  /* ---- تبويب المحلات ---- */
  function viewShops() {
    const items = state.shops.map((s) => ({ s, st: statusOf(s), d: pos ? U.hav(pos, s) : null }));
    const todo = items.filter((x) => x.st === 'pending').length;
    const shown = items.filter((x) => shopFilter === 'all' || (shopFilter === 'todo' ? x.st === 'pending' : x.st !== 'pending'));
    shown.sort((a, b) => {
      const ia = state.route.indexOf(a.s.id);
      const ib = state.route.indexOf(b.s.id);
      if (ia >= 0 && ib >= 0) return ia - ib;
      if (ia >= 0) return -1;
      if (ib >= 0) return 1;
      if (a.d != null && b.d != null) return a.d - b.d;
      return a.s.name.localeCompare(b.s.name, 'ar');
    });
    const chip = (v, t) => `<button class="chip ${shopFilter === v ? 'on' : ''}" data-act="filter" data-v="${v}">${t}</button>`;
    const rows = shown
      .map(({ s, st, d }) => {
        const ot = U.sum(orderOf(s));
        const dt = U.sum(deliveredOf(s.id));
        const pct = ot ? Math.min(100, (dt / ot) * 100) : dt ? 100 : 0;
        const ri = state.route.indexOf(s.id);
        const sym = st === 'done' ? '✓' : st === 'partial' ? '½' : st === 'closed' ? '✕' : ri >= 0 ? ri + 1 : '•';
        return `<div class="shop-row st-${st}" data-act="shop" data-id="${s.id}"><div class="dot">${sym}</div>
          <div class="grow"><b>${esc(s.name)}</b><br><small>${d != null ? '📏 ' + U.fmtDist(d) + ' · ' : ''}📦 ${dt}/${ot}${s.address ? ' · ' + esc(s.address) : ''}</small>
          <div class="bar" style="margin-top:5px"><i style="width:${pct}%"></i></div></div>
          <button class="btn sm" data-act="fly" data-id="${s.id}">📍</button></div>`;
      })
      .join('');
    return `<div class="row"><h3 class="grow">المحلات (${state.shops.length})</h3><button class="btn primary" data-act="addShop">➕ محل</button></div>
      <div class="chips">${chip('all', 'الكل ' + state.shops.length)}${chip('todo', 'المتبقي ' + todo)}${chip('done', 'تمّت زيارتها ' + (state.shops.length - todo))}</div>
      ${rows || '<div class="card">لا توجد محلات هنا بعد. اضغط ➕ محل، أو جرّب «بيانات تجريبية» من تبويب التقرير.</div>'}`;
  }

  /* ---- تبويب الشاحنة ---- */
  function viewStock() {
    const d = day();
    const del = deliveredAll(d);
    const ord = ordersAll(d);
    const L = U.sum(d.loaded);
    const X = U.sum(del);
    const rem = Math.max(0, U.round2(L - X));
    const cards = state.products
      .map((p) => {
        const l = +d.loaded[p.id] || 0;
        const x = del[p.id] || 0;
        const r = U.round2(l - x);
        const need = ord[p.id] || 0;
        const short = U.round2(need - l);
        const pct = l ? Math.min(100, (x / l) * 100) : 0;
        return `<div class="card"><div class="row"><b class="grow">${p.emoji} ${esc(p.name)} <small>(${esc(p.unit)})</small></b><button class="btn sm" data-act="editProduct" data-id="${p.id}">⚙️</button></div>
          <div class="row gap"><div class="stepper"><button data-act="ld" data-d="-1" data-id="${p.id}">−</button>
          <input type="number" inputmode="decimal" step="any" min="0" value="${l}" data-bind="loaded" data-id="${p.id}"><button data-act="ld" data-d="1" data-id="${p.id}">+</button></div>
          <div class="grow"><small>سُلِّم ${x} · <b class="${r < 0 ? 'r' : ''}">متبقي ${r}</b></small><div class="bar"><i style="width:${pct}%"></i></div></div></div>
          ${need ? `<small class="${short > 0 ? 'w' : ''}">طلبيات اليوم: ${need}${short > 0 ? ' — ناقص ' + short : ' ✓'}</small>` : ''}</div>`;
      })
      .join('');
    return `<h3>حمولة الشاحنة</h3>
      <div class="stat-grid"><div class="stat"><small>المحمَّل</small><b>${L}</b></div><div class="stat"><small>المتبقي في الشاحنة</small><b>${rem}</b></div></div>
      ${cards}
      <div class="row wrap"><button class="btn" data-act="addProduct">➕ سلعة جديدة</button><button class="btn blue" data-act="loadByOrders">⚡ حمّل حسب طلبيات اليوم</button></div>
      <p><small>ارتفاع العمود الأزرق على الخريطة فوق الشاحنة = ما بقي في الحمولة. الأعمدة الرمادية الشفافة = طلبية كل محل، والخضراء = ما سُلِّم فعلاً.</small></p>`;
  }

  /* ---- تبويب المسار ---- */
  function viewRoute() {
    const d = day();
    const stops = state.route.map(shopById).filter((s) => s && statusOf(s) === 'pending');
    const eta = etaList();
    const list = stops
      .map(
        (s, i) => `<div class="shop-row st-pending"><div class="dot">${i + 1}</div>
        <div class="grow" data-act="shop" data-id="${s.id}"><b>${esc(s.name)}</b><br><small>${eta[i] != null ? '🕒 بعد ' + U.fmtDur(eta[i]) + ' · ' : ''}${itemsText(orderOf(s))}</small></div>
        <button class="btn sm" data-act="up" data-id="${s.id}">▲</button><button class="btn sm" data-act="down" data-id="${s.id}">▼</button></div>`
      )
      .join('');
    const total = routeInfo ? routeInfo.dur + stops.length * DWELL : 0;
    const summary = routeInfo
      ? `<div class="stat-grid"><div class="stat"><small>${routeInfo.approx ? 'المسافة (تقديرية)' : 'مسافة الطريق'}</small><b>${U.fmtDist(routeInfo.dist)}</b></div>
         <div class="stat"><small>الوقت المتوقع (مع التسليم)</small><b>${U.fmtDur(total)}</b></div></div>${routeInfo.approx ? '<p><small>⚠️ لم نصل لخدمة الطرق، رُسم خط مستقيم كتقدير.</small></p>' : ''}`
      : '';
    const dur = d.started ? (d.active ? Date.now() : d.ended || d.started) - d.started : 0;
    return `<div class="row wrap"><h3 class="grow">مسار اليوم</h3><button class="btn primary" data-act="plan">⚡ رتّب تلقائياً</button><button class="btn" data-act="refreshRoute">🔄</button></div>
      ${summary}${list || '<div class="card">لا يوجد مسار بعد. اضغط «رتّب تلقائياً» ليرتّب التطبيق المحلات المتبقية من الأقرب إلى الأبعد بأقصر طريق.</div>'}
      <h4>تسجيل الرحلة</h4>
      <div class="card"><div class="row"><div class="grow"><b>${d.active ? '🔴 جارٍ التسجيل' : d.started ? '⏸ متوقف' : '⚪ لم تبدأ'}</b><br><small>📏 ${U.fmtDist(d.dist)} · ⏱️ ${d.started ? U.fmtDur(dur / 1000) : '—'} · ${d.track.length} نقطة</small></div>
        <button class="btn ${d.active ? 'danger' : 'primary'}" data-act="trip">${d.active ? '⏹ إنهاء' : d.started ? '▶️ استئناف' : '▶️ ابدأ الرحلة'}</button></div></div>`;
  }

  /* ---- تبويب التقرير ---- */
  function dayStats(d) {
    const del = deliveredAll(d);
    const visited = state.shops.filter((s) => statusOf(s, d) !== 'pending').length;
    const paid = d.events.reduce((a, e) => a + (+e.paid || 0), 0);
    const dur = d.started ? (d.active ? Date.now() : d.ended || d.started) - d.started : 0;
    return { del, visited, paid, dur };
  }
  function viewReport() {
    const d = day();
    const st = dayStats(d);
    const rows = state.products
      .filter((p) => (st.del[p.id] || 0) > 0 || (d.loaded[p.id] || 0) > 0)
      .map((p) => `<tr><td>${p.emoji} ${esc(p.name)}</td><td>${d.loaded[p.id] || 0}</td><td class="g">${st.del[p.id] || 0}</td><td>${U.round2((d.loaded[p.id] || 0) - (st.del[p.id] || 0))}</td></tr>`)
      .join('');
    const keys = Object.keys(state.days).filter((k) => state.days[k].track.length > 1).sort().reverse();
    const hasDemo = state.shops.some((s) => s.demo);
    return `<h3>تقرير ${esc(state.today)}</h3>
      <div class="stat-grid"><div class="stat"><small>محلات تمّت</small><b>${st.visited}/${state.shops.length}</b></div><div class="stat"><small>المبالغ المحصّلة</small><b>${money(st.paid)}</b></div>
      <div class="stat"><small>المسافة</small><b>${U.fmtDist(d.dist)}</b></div><div class="stat"><small>المدة</small><b>${d.started ? U.fmtDur(st.dur / 1000) : '—'}</b></div></div>
      ${rows ? `<table class="t"><tr><th>السلعة</th><th>حُمِّل</th><th>سُلِّم</th><th>تبقّى</th></tr>${rows}</table>` : ''}
      <h4>4D — إعادة تشغيل اليوم على الخريطة</h4>
      <div class="row"><select id="replayDay" ${keys.length ? '' : 'disabled'}>${keys.map((k) => `<option value="${k}">${k === 'demo' ? '🎬 تجريبي' : esc(k)}</option>`).join('') || '<option>لا توجد رحلات مسجّلة</option>'}</select>
        <button class="btn blue" data-act="replay" ${keys.length ? '' : 'disabled'}>🌐 شغّل</button></div>
      <h4>مشاركة وتصدير</h4>
      <div class="row wrap"><button class="btn" data-act="share">📤 مشاركة الملخص</button><button class="btn" data-act="csv">📄 CSV لليوم</button><button class="btn" data-act="csvAll">📄 CSV كل الأيام</button></div>
      <h4>الأيام والنسخ الاحتياطي</h4>
      <div class="row wrap"><button class="btn" data-act="newDay">🌅 يوم جديد</button><button class="btn" data-act="backup">💾 نسخة احتياطية</button><button class="btn" data-act="restore">📥 استرجاع</button></div>
      <h4>الإعدادات</h4>
      <label class="f">نصف قطر تنبيه الوصول: <b id="radiusVal">${state.settings.radius}</b> م<input type="range" min="30" max="200" step="10" value="${state.settings.radius}" data-bind="radius"></label>
      <label class="f row"><input type="checkbox" data-bind="voice" ${state.settings.voice ? 'checked' : ''} style="width:auto"> تنبيه صوتي عند الوصول</label>
      <div class="row wrap"><button class="btn" data-act="demo">🎬 بيانات تجريبية</button>${hasDemo ? '<button class="btn" data-act="delDemo">🧹 حذف التجريبية</button>' : ''}<button class="btn danger" data-act="wipe">🗑 مسح كل البيانات</button></div>
      <p><small>جميع بياناتك محفوظة على هاتفك فقط. خرائط © OpenStreetMap / OpenFreeMap — الأقمار الصناعية © Esri.</small></p>`;
  }

  /* ================= النوافذ المنبثقة ================= */
  function openModal(html, opts = {}) {
    closeModal();
    const root = $('#modalRoot');
    root.innerHTML = `<div class="backdrop"></div><div class="modal" role="dialog">${html}</div>`;
    root.classList.add('on');
    const m = root.querySelector('.modal');
    if (!opts.sticky) root.querySelector('.backdrop').addEventListener('click', closeModal);
    if (opts.onMount) opts.onMount(m);
    return m;
  }
  function closeModal() {
    const root = $('#modalRoot');
    root.classList.remove('on');
    root.innerHTML = '';
  }

  /* ---- تفاصيل المحل ---- */
  function openShop(id) {
    const s = shopById(id);
    if (!s) return;
    const d = day();
    const ord = orderOf(s, d);
    const del = deliveredOf(id, d);
    const st = statusOf(s, d);
    const pids = Array.from(new Set(Object.keys(ord).concat(Object.keys(del))));
    const rows = pids
      .map((pid) => {
        const p = prod(pid) || { name: 'سلعة محذوفة', emoji: '📦' };
        const o = ord[pid] || 0;
        const x = del[pid] || 0;
        const left = Math.max(0, U.round2(o - x));
        return `<tr><td>${p.emoji} ${esc(p.name)}</td><td>${o}</td><td class="g">${x}</td><td class="${left ? 'w' : 'g'}">${left}</td></tr>`;
      })
      .join('');
    const evs = d.events.filter((e) => e.shopId === id).sort((a, b) => a.t - b.t);
    const paid = evs.reduce((a, e) => a + (+e.paid || 0), 0);
    const evHtml = evs
      .map(
        (e) => `<div class="row" style="padding:6px 0;border-bottom:1px solid var(--line)"><div class="grow"><b>${U.timeStr(e.t)}</b> ${e.closed ? '🚫 المحل مغلق' : itemsText(e.items)}${e.paid ? ' · 💰 ' + money(e.paid) : ''}${e.note ? '<br><small>' + esc(e.note) + '</small>' : ''}</div>
        <button class="btn sm" data-act="delEvent" data-id="${e.id}">↩</button></div>`
      )
      .join('');
    openModal(
      `<div class="row"><h2 class="grow">${esc(s.name)}</h2><span class="chip-st st-${st}">${STATUS_TXT[st]}</span></div>
      ${s.address ? `<p>📍 ${esc(s.address)}</p>` : ''}${s.note ? `<p><small>📝 ${esc(s.note)}</small></p>` : ''}
      ${pids.length ? `<table class="t"><tr><th>السلعة</th><th>مطلوب</th><th>سُلِّم</th><th>باقٍ</th></tr>${rows}</table>` : '<p><small>لا توجد طلبية لهذا المحل اليوم.</small></p>'}
      ${paid ? `<p>💰 المحصّل اليوم: <b>${money(paid)}</b></p>` : ''}
      ${evHtml ? `<h4>سجل اليوم</h4>${evHtml}` : ''}
      <div class="row wrap gap"><button class="btn primary grow" data-act="deliver">📦 تسليم</button><button class="btn" data-act="order">📝 طلبية اليوم</button></div>
      <div class="row wrap gap"><a class="btn" href="${gmapsUrl(s)}" target="_blank" rel="noopener">🧭 خرائط جوجل</a><a class="btn" href="${wazeUrl(s)}" target="_blank" rel="noopener">🚗 Waze</a>
        ${s.phone ? `<a class="btn" href="tel:${esc(s.phone)}">📞 اتصال</a>` : ''}</div>
      <div class="row wrap gap"><button class="btn" data-act="show">📍 على الخريطة</button><button class="btn" data-act="edit">✏️ تعديل</button><button class="btn danger" data-act="closed">🚫 مغلق</button></div>`,
      {
        onMount: (m) =>
          m.addEventListener('click', (ev) => {
            const b = ev.target.closest('[data-act]');
            if (!b) return;
            const a = b.dataset.act;
            if (a === 'deliver') openDelivery(id);
            else if (a === 'order') openOrderEdit(id);
            else if (a === 'edit') openShopForm({ id });
            else if (a === 'show') {
              closeModal();
              closeSheet();
              flyToShop(id);
            } else if (a === 'closed') {
              day().events.push({ id: uid(), t: Date.now(), shopId: id, items: {}, closed: true });
              save();
              closeModal();
              afterChange();
              toast('تم تسجيل: المحل مغلق');
            } else if (a === 'delEvent') {
              if (!confirm('حذف هذه العملية وإرجاع الكمية للشاحنة؟')) return;
              const dd = day();
              dd.events = dd.events.filter((e) => e.id !== b.dataset.id);
              save();
              afterChange();
              openShop(id);
            }
          }),
      }
    );
  }

  /* ---- نافذة التسليم ---- */
  function openDelivery(id) {
    const s = shopById(id);
    if (!s) return;
    const d = day();
    const ord = orderOf(s, d);
    const del = deliveredOf(id, d);
    const rem = remainingMap(d);
    const prods = state.products.filter((p) => (ord[p.id] || 0) > 0 || (d.loaded[p.id] || 0) > 0);
    if (!prods.length) {
      toast('أضف سلعاً وحمّل الشاحنة أولاً');
      closeModal();
      setTab('stock');
      openSheet();
      return;
    }
    const rows = prods
      .map((p) => {
        const o = ord[p.id] || 0;
        const x = del[p.id] || 0;
        const max = Math.max(0, rem[p.id] || 0);
        const def = Math.min(Math.max(0, o - x), max);
        return `<div class="dl-row"><div class="grow"><b>${p.emoji} ${esc(p.name)}</b><br><small>مطلوب ${o} · سُلِّم ${x} · بالشاحنة ${max}</small></div>
          <div class="stepper"><button data-step="-1">−</button><input type="number" inputmode="decimal" step="any" min="0" max="${max}" value="${def}" data-pid="${p.id}"><button data-step="1">+</button></div></div>`;
      })
      .join('');
    openModal(
      `<h2>📦 تسليم — ${esc(s.name)}</h2>${rows}
      <label class="f gap">💰 المبلغ المحصّل (${CUR}) — اختياري<input id="dl_paid" type="number" inputmode="decimal" min="0" placeholder="0"></label>
      <label class="f">ملاحظة<input id="dl_note" type="text" placeholder="مثال: بقي عليه دين"></label>
      <div class="row wrap"><button class="btn primary grow" data-act="ok">✅ تأكيد التسليم</button><button class="btn" data-act="cancel">إلغاء</button></div>`,
      {
        sticky: true,
        onMount: (m) => {
          const clampInput = (inp) => {
            const max = +inp.max || 0;
            let v = parseFloat(inp.value);
            if (isNaN(v) || v < 0) v = 0;
            if (v > max) v = max;
            inp.value = U.round2(v);
          };
          $$('input[data-pid]', m).forEach((inp) => inp.addEventListener('change', () => clampInput(inp)));
          m.addEventListener('click', (ev) => {
            const st = ev.target.closest('[data-step]');
            if (st) {
              const inp = st.parentElement.querySelector('input');
              inp.value = (parseFloat(inp.value) || 0) + +st.dataset.step;
              clampInput(inp);
              return;
            }
            const b = ev.target.closest('[data-act]');
            if (!b) return;
            if (b.dataset.act === 'cancel') return closeModal();
            const items = {};
            $$('input[data-pid]', m).forEach((inp) => {
              clampInput(inp);
              const q = parseFloat(inp.value) || 0;
              if (q > 0) items[inp.dataset.pid] = q;
            });
            if (!U.sum(items)) {
              toast('اكتب كمية واحدة على الأقل — أو اختر «مغلق» من تفاصيل المحل');
              return;
            }
            if (pos && U.hav(pos, s) > 600 && !confirm('أنت تبعد حوالي ' + U.fmtDist(U.hav(pos, s)) + ' عن هذا المحل. هل تريد تسجيل التسليم؟')) return;
            const paid = parseFloat($('#dl_paid', m).value) || 0;
            const note = $('#dl_note', m).value.trim();
            day().events.push({ id: uid(), t: Date.now(), shopId: id, items, paid, note, lat: pos ? pos.lat : null, lng: pos ? pos.lng : null });
            save();
            closeModal();
            afterChange();
            pulseMarker(id);
            toast('✅ تم تسليم ' + itemsText(items) + ' لـ ' + s.name);
          });
        },
      }
    );
  }

  /* ---- تعديل طلبية اليوم ---- */
  function openOrderEdit(id) {
    const s = shopById(id);
    const d = day();
    const ord = orderOf(s, d);
    const rows = state.products
      .map(
        (p) => `<div class="dl-row"><div class="grow"><b>${p.emoji} ${esc(p.name)}</b> <small>(${esc(p.unit)})</small></div>
        <div class="stepper"><button data-step="-1">−</button><input type="number" inputmode="decimal" step="any" min="0" value="${ord[p.id] || 0}" data-pid="${p.id}"><button data-step="1">+</button></div></div>`
      )
      .join('');
    openModal(
      `<h2>📝 طلبية اليوم — ${esc(s.name)}</h2>${rows}
      <label class="f row gap"><input type="checkbox" id="od_usual" style="width:auto"> اجعلها طلبيته المعتادة كل يوم</label>
      <div class="row wrap"><button class="btn primary grow" data-act="ok">حفظ</button><button class="btn" data-act="cancel">إلغاء</button></div>`,
      {
        sticky: true,
        onMount: (m) =>
          m.addEventListener('click', (ev) => {
            const st = ev.target.closest('[data-step]');
            if (st) {
              const inp = st.parentElement.querySelector('input');
              inp.value = Math.max(0, U.round2((parseFloat(inp.value) || 0) + +st.dataset.step));
              return;
            }
            const b = ev.target.closest('[data-act]');
            if (!b) return;
            if (b.dataset.act === 'cancel') return closeModal();
            const m2 = {};
            $$('input[data-pid]', m).forEach((inp) => {
              const q = parseFloat(inp.value) || 0;
              if (q > 0) m2[inp.dataset.pid] = q;
            });
            day().orders[id] = m2;
            if ($('#od_usual', m).checked) s.usual = Object.assign({}, m2);
            save();
            closeModal();
            afterChange();
          }),
      }
    );
  }

  /* ---- نموذج المحل ---- */
  let formDraft = null;
  function openShopForm(opts = {}) {
    const ex = opts.id ? shopById(opts.id) : null;
    const v = opts.draft || (ex ? { name: ex.name, phone: ex.phone || '', address: ex.address || '', note: ex.note || '', usual: Object.assign({}, ex.usual || {}), lat: ex.lat, lng: ex.lng } : { name: '', phone: '', address: '', note: '', usual: {}, lat: null, lng: null });
    const cur = { lat: v.lat, lng: v.lng };
    const usualRows = state.products
      .map(
        (p) => `<div class="dl-row"><div class="grow"><b>${p.emoji} ${esc(p.name)}</b> <small>(${esc(p.unit)})</small></div>
        <div class="stepper"><button data-step="-1">−</button><input type="number" inputmode="decimal" step="any" min="0" value="${(v.usual && v.usual[p.id]) || 0}" data-u="${p.id}"><button data-step="1">+</button></div></div>`
      )
      .join('');
    openModal(
      `<h2>${ex ? '✏️ تعديل المحل' : '🏪 محل جديد'}</h2>
      <label class="f">اسم المحل *<input id="f_name" type="text" value="${esc(v.name)}" placeholder="مثال: بقالة السلام"></label>
      <label class="f">الهاتف<input id="f_phone" type="tel" value="${esc(v.phone)}" placeholder="05 / 06 / 07 …"></label>
      <label class="f">العنوان / وصف المكان<input id="f_addr" type="text" value="${esc(v.address)}" placeholder="الشارع، الحي، علامة مميزة"></label>
      <div class="card"><div class="row"><div class="grow"><b>📍 الموقع</b><br><small id="f_coord"></small></div><button class="btn sm" data-act="move">نقل على الخريطة</button></div>
        <div class="row gap"><input id="f_paste" type="text" placeholder="الصق رابط خرائط جوجل أو إحداثيات"><button class="btn sm" data-act="paste">تطبيق</button></div></div>
      <h4>الطلبية المعتادة (تُطبَّق كل يوم)</h4>${usualRows}
      <label class="f gap">ملاحظات<textarea id="f_note">${esc(v.note)}</textarea></label>
      <div class="row wrap"><button class="btn primary grow" data-act="save">حفظ</button><button class="btn" data-act="cancel">إلغاء</button>${ex ? '<button class="btn danger" data-act="del">حذف</button>' : ''}</div>`,
      {
        sticky: true,
        onMount: (m) => {
          const showCoord = () => {
            $('#f_coord', m).textContent = cur.lat != null ? cur.lat.toFixed(5) + ' ، ' + cur.lng.toFixed(5) : 'لم يُحدَّد';
          };
          showCoord();
          const collect = () => {
            const usual = {};
            $$('input[data-u]', m).forEach((inp) => {
              const q = parseFloat(inp.value) || 0;
              if (q > 0) usual[inp.dataset.u] = q;
            });
            return { id: ex ? ex.id : null, name: $('#f_name', m).value.trim(), phone: $('#f_phone', m).value.trim(), address: $('#f_addr', m).value.trim(), note: $('#f_note', m).value.trim(), usual, lat: cur.lat, lng: cur.lng };
          };
          m.addEventListener('click', (ev) => {
            const st = ev.target.closest('[data-step]');
            if (st) {
              const inp = st.parentElement.querySelector('input');
              inp.value = Math.max(0, U.round2((parseFloat(inp.value) || 0) + +st.dataset.step));
              return;
            }
            const b = ev.target.closest('[data-act]');
            if (!b) return;
            const a = b.dataset.act;
            if (a === 'cancel') closeModal();
            else if (a === 'paste') {
              const c = U.parseCoords($('#f_paste', m).value);
              if (!c) return toast('لم أجد إحداثيات في النص. الروابط المختصرة (goo.gl) لا تُقرأ — افتحها ثم انسخ الرابط الطويل.', 4500);
              cur.lat = c.lat;
              cur.lng = c.lng;
              showCoord();
              toast('تم تحديد الموقع ✅');
            } else if (a === 'move') {
              formDraft = collect();
              startPick('move');
            } else if (a === 'del') {
              if (!confirm('حذف «' + ex.name + '» نهائياً؟')) return;
              state.shops = state.shops.filter((s) => s.id !== ex.id);
              state.route = state.route.filter((x) => x !== ex.id);
              save();
              closeModal();
              afterChange();
              toast('تم الحذف');
            } else if (a === 'save') {
              const f = collect();
              if (!f.name) return toast('اكتب اسم المحل');
              if (f.lat == null) return toast('حدّد موقع المحل أولاً');
              if (ex) Object.assign(ex, { name: f.name, phone: f.phone, address: f.address, note: f.note, usual: f.usual, lat: f.lat, lng: f.lng });
              else state.shops.push({ id: uid(), name: f.name, phone: f.phone, address: f.address, note: f.note, usual: f.usual, lat: f.lat, lng: f.lng });
              save();
              closeModal();
              afterChange();
              toast(ex ? 'تم الحفظ ✅' : 'تمت إضافة المحل ✅ — يمكنك ترتيب المسار من تبويب «المسار»');
            }
          });
        },
      }
    );
  }

  /* ---- نموذج السلعة ---- */
  function openProductForm(id) {
    const ex = id ? prod(id) : null;
    const v = ex || { name: '', emoji: '📦', unit: 'كرتون', vol: 1 };
    openModal(
      `<h2>${ex ? '⚙️ تعديل السلعة' : '➕ سلعة جديدة'}</h2>
      <label class="f">الاسم *<input id="p_name" type="text" value="${esc(v.name)}"></label>
      <div class="row"><label class="f grow">الرمز<input id="p_emoji" type="text" value="${esc(v.emoji)}"></label><label class="f grow">الوحدة<input id="p_unit" type="text" value="${esc(v.unit)}"></label></div>
      <label class="f">الحجم النسبي للوحدة (يحدد ارتفاع العمود على الخريطة)<input id="p_vol" type="number" step="any" min="0.1" value="${v.vol}"></label>
      <div class="row wrap"><button class="btn primary grow" data-act="save">حفظ</button><button class="btn" data-act="cancel">إلغاء</button>${ex ? '<button class="btn danger" data-act="del">حذف</button>' : ''}</div>`,
      {
        sticky: true,
        onMount: (m) =>
          m.addEventListener('click', (ev) => {
            const b = ev.target.closest('[data-act]');
            if (!b) return;
            const a = b.dataset.act;
            if (a === 'cancel') return closeModal();
            if (a === 'del') {
              if (!confirm('حذف السلعة؟ ستبقى سجلاتها القديمة لكن لن تظهر باسمها.')) return;
              state.products = state.products.filter((p) => p.id !== id);
            } else {
              const name = $('#p_name', m).value.trim();
              if (!name) return toast('اكتب اسم السلعة');
              const o = { name, emoji: $('#p_emoji', m).value.trim() || '📦', unit: $('#p_unit', m).value.trim() || 'وحدة', vol: parseFloat($('#p_vol', m).value) > 0 ? parseFloat($('#p_vol', m).value) : 1 };
              if (ex) Object.assign(ex, o);
              else state.products.push(Object.assign({ id: 'p' + uid() }, o));
            }
            save();
            closeModal();
            afterChange();
          }),
      }
    );
  }

  /* ---- اختيار موقع على الخريطة ---- */
  let pick = null;
  function startPick(mode) {
    if (!map) return toast('الخريطة غير متاحة الآن — أعد فتح التطبيق مع الإنترنت');
    pick = { mode };
    closeModal();
    closeSheet();
    setFollow(false);
    document.body.classList.add('picking');
    $('#crosshair').classList.remove('hidden');
    $('#pickBar').classList.remove('hidden');
    if (mode === 'new' && pos) map.flyTo({ center: [pos.lng, pos.lat], zoom: 17.5, pitch: 0, duration: 800 });
  }
  function endPick() {
    pick = null;
    document.body.classList.remove('picking');
    $('#crosshair').classList.add('hidden');
    $('#pickBar').classList.add('hidden');
  }
  function onPick(kind) {
    if (!pick) return;
    if (kind === 'cancel') {
      const was = pick.mode;
      endPick();
      if (was === 'move' && formDraft) openShopForm({ id: formDraft.id, draft: formDraft });
      return;
    }
    let c;
    if (kind === 'gps') {
      if (!pos) return toast('ننتظر إشارة GPS…');
      c = { lat: pos.lat, lng: pos.lng };
      map.easeTo({ center: [c.lng, c.lat], zoom: 18, duration: 500 });
    } else {
      const mc = map.getCenter();
      c = { lat: mc.lat, lng: mc.lng };
    }
    const mode = pick.mode;
    endPick();
    if (mode === 'move' && formDraft) {
      formDraft.lat = c.lat;
      formDraft.lng = c.lng;
      openShopForm({ id: formDraft.id, draft: formDraft });
    } else openShopForm({ draft: { name: '', phone: '', address: '', note: '', usual: {}, lat: c.lat, lng: c.lng } });
  }

  /* ================= تحديث شامل ================= */
  function afterChange() {
    renderAll();
    if (state.route.length) {
      state.route = state.route.filter((id) => {
        const s = shopById(id);
        return s && statusOf(s) === 'pending';
      });
      clearTimeout(afterChange.t);
      afterChange.t = setTimeout(fetchRoute, 500);
    }
  }
  function renderAll() {
    renderMarkers();
    renderCargo();
    renderTrackLine();
    renderSheet();
    updateTruck();
  }

  /* ================= 4D: إعادة تشغيل اليوم ================= */
  const replay = { active: false, playing: false, raf: 0, last: 0, cur: 0, t0: 0, t1: 0, pts: [], events: [], evIdx: 0, speed: 60, heading: 0, smooth: null, lastIdx: -1, lastCargo: 0, marker: null, d: null, dragging: false };

  function startReplay(key) {
    const d = state.days[key];
    if (!d || d.track.length < 2) return toast('لا توجد رحلة مسجّلة لهذا اليوم');
    if (!map) return toast('الخريطة غير متاحة');
    const R = replay;
    R.d = d;
    R.pts = d.track.map((p) => ({ t: p[0], lat: p[1], lng: p[2] })).sort((a, b) => a.t - b.t);
    R.events = d.events.filter((e) => shopById(e.shopId)).slice().sort((a, b) => a.t - b.t);
    R.t0 = R.pts[0].t;
    R.t1 = R.pts[R.pts.length - 1].t;
    R.cur = R.t0;
    R.evIdx = 0;
    R.lastIdx = -1;
    R.smooth = null;
    R.heading = U.bearing(R.pts[0], R.pts[Math.min(5, R.pts.length - 1)]);
    R.zoom = 16.5;
    R.active = true;
    R.playing = true;
    R.speed = +$('#rpSpeed').value || 60;
    $('#rpTitle').textContent = 'إعادة تشغيل ' + (key === 'demo' ? '🎬 التجريبي' : key);
    $('#rpEvent').textContent = '';
    closeSheet();
    closeModal();
    setFollow(false);
    document.body.classList.add('replaying');
    $('#replayBar').classList.remove('hidden');
    if (truckMarker) truckMarker.getElement().style.display = 'none';
    $('#rpPlay').textContent = '⏸';
    renderReplay({ force: true, silent: true });
    R.last = performance.now();
    R.raf = requestAnimationFrame(tickReplay);
  }
  function stopReplay() {
    const R = replay;
    cancelAnimationFrame(R.raf);
    R.active = false;
    R.playing = false;
    if (R.marker) {
      R.marker.remove();
      R.marker = null;
    }
    D.replay = EMPTY;
    setSrc('replay');
    document.body.classList.remove('replaying');
    $('#replayBar').classList.add('hidden');
    if (truckMarker) truckMarker.getElement().style.display = '';
    renderCargo();
    if (map) map.easeTo({ pitch: 50, bearing: 0, zoom: 15.5, duration: 700 });
  }
  function tickReplay(ts) {
    const R = replay;
    if (!R.active || !R.playing) return;
    const dt = Math.min(0.1, (ts - R.last) / 1000);
    R.last = ts;
    R.cur = Math.min(R.t1, R.cur + dt * R.speed * 1000);
    renderReplay();
    if (R.cur >= R.t1) {
      R.playing = false;
      $('#rpPlay').textContent = '↻';
      return;
    }
    R.raf = requestAnimationFrame(tickReplay);
  }
  function renderReplay(opts = {}) {
    const R = replay;
    const pts = R.pts;
    let lo = 0;
    let hi = pts.length - 1;
    while (lo < hi) {
      const mid = (lo + hi + 1) >> 1;
      if (pts[mid].t <= R.cur) lo = mid;
      else hi = mid - 1;
    }
    const a = pts[lo];
    const b = pts[Math.min(lo + 1, pts.length - 1)];
    const f = b.t > a.t ? U.clamp((R.cur - a.t) / (b.t - a.t), 0, 1) : 0;
    const p = { lat: a.lat + (b.lat - a.lat) * f, lng: a.lng + (b.lng - a.lng) * f };
    if (U.hav(a, b) > 2) R.heading = U.bearing(a, b);
    R.smooth = R.smooth == null ? R.heading : R.smooth + U.angleDiff(R.smooth, R.heading) * 0.08;
    if (!R.marker) {
      const el = document.createElement('div');
      el.className = 'truck replay';
      el.innerHTML = '<div class="truck-ring"></div><svg viewBox="0 0 40 40"><path d="M20 3 L34 35 L20 28 L6 35 Z" fill="#a855f7" stroke="#fff" stroke-width="3" stroke-linejoin="round"/></svg>';
      R.marker = new maplibregl.Marker({ element: el, rotationAlignment: 'map', pitchAlignment: 'map' }).setLngLat([p.lng, p.lat]).addTo(map);
    }
    R.marker.setLngLat([p.lng, p.lat]).setRotation(R.heading);
    map.jumpTo({ center: [p.lng, p.lat], bearing: R.smooth, pitch: 62, zoom: R.zoom });
    if (lo !== R.lastIdx || opts.force) {
      R.lastIdx = lo;
      D.replay = lineFeat(pts.slice(0, lo + 1).map((q) => [q.lng, q.lat]).concat([[p.lng, p.lat]]));
      setSrc('replay');
    }
    while (R.evIdx < R.events.length && R.events[R.evIdx].t <= R.cur) {
      if (!opts.silent) showReplayEvent(R.events[R.evIdx]);
      R.evIdx++;
      R.lastCargo = 0;
    }
    const now = performance.now();
    if (now - R.lastCargo > 120 || opts.force) {
      R.lastCargo = now;
      D.cargo = buildCargo(R.d, R.cur, p);
      setSrc('cargo');
    }
    $('#rpTime').textContent = U.timeStr(R.cur);
    if (!R.dragging) $('#rpSlider').value = R.t1 > R.t0 ? Math.round(((R.cur - R.t0) / (R.t1 - R.t0)) * 1000) : 0;
  }
  function showReplayEvent(e) {
    const s = shopById(e.shopId);
    if (!s) return;
    $('#rpEvent').textContent = e.closed ? `🚫 ${U.timeStr(e.t)} — ${s.name}: مغلق` : `📦 ${U.timeStr(e.t)} — ${s.name}: ${itemsText(e.items)}`;
    pulseMarker(e.shopId);
  }
  function bindReplayBar() {
    $('#rpPlay').addEventListener('click', () => {
      const R = replay;
      if (!R.active) return;
      if (R.cur >= R.t1) {
        R.cur = R.t0;
        R.evIdx = 0;
        R.lastIdx = -1;
      }
      R.playing = !R.playing;
      $('#rpPlay').textContent = R.playing ? '⏸' : '▶';
      if (R.playing) {
        R.last = performance.now();
        R.raf = requestAnimationFrame(tickReplay);
      }
    });
    $('#rpSpeed').addEventListener('change', (e) => (replay.speed = +e.target.value || 60));
    $('#rpClose').addEventListener('click', stopReplay);
    const sl = $('#rpSlider');
    sl.addEventListener('pointerdown', () => (replay.dragging = true));
    sl.addEventListener('pointerup', () => (replay.dragging = false));
    sl.addEventListener('input', () => {
      const R = replay;
      if (!R.active) return;
      R.cur = R.t0 + ((R.t1 - R.t0) * +sl.value) / 1000;
      let n = 0;
      while (n < R.events.length && R.events[n].t <= R.cur) n++;
      R.evIdx = n;
      $('#rpEvent').textContent = '';
      renderReplay({ force: true, silent: true });
    });
  }

  /* ================= أدوات البيانات ================= */
  function download(name, text, type) {
    const blob = new Blob([text], { type: type || 'text/csv;charset=utf-8' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = name;
    document.body.appendChild(a);
    a.click();
    setTimeout(() => {
      URL.revokeObjectURL(a.href);
      a.remove();
    }, 1500);
  }
  function csvRows(keys) {
    const rows = [['التاريخ', 'الوقت', 'المحل', 'السلعة', 'الكمية', 'الوحدة', 'المبلغ المحصّل (' + CUR + ')', 'ملاحظة', 'الحالة']];
    for (const k of keys) {
      const d = state.days[k];
      if (!d) continue;
      for (const e of d.events.slice().sort((a, b) => a.t - b.t)) {
        const s = shopById(e.shopId);
        const sn = s ? s.name : '(محل محذوف)';
        if (e.closed) {
          rows.push([k, U.timeStr(e.t), sn, '', '', '', '', e.note || '', 'مغلق']);
          continue;
        }
        let first = true;
        for (const pid in e.items) {
          const p = prod(pid);
          rows.push([k, U.timeStr(e.t), sn, p ? p.name : pid, e.items[pid], p ? p.unit : '', first ? e.paid || 0 : '', first ? e.note || '' : '', 'تم']);
          first = false;
        }
      }
    }
    return rows;
  }
  function summaryText() {
    const d = day();
    const st = dayStats(d);
    const lines = ['📦 تقرير التوصيل — ' + state.today, `🏪 المحلات: ${st.visited}/${state.shops.length}`];
    for (const p of state.products) if (st.del[p.id]) lines.push(`• ${p.name}: ${st.del[p.id]} ${p.unit}`);
    lines.push('💰 المحصّل: ' + money(st.paid));
    if (d.dist) lines.push('🛣️ المسافة: ' + U.fmtDist(d.dist) + (d.started ? ' · ⏱️ ' + U.fmtDur(st.dur / 1000) : ''));
    const left = state.shops.filter((s) => statusOf(s) === 'pending').map((s) => s.name);
    if (left.length) lines.push('⏳ لم تُزَر: ' + left.join('، '));
    return lines.join('\n');
  }
  function startNewDay() {
    const prev = day();
    if (prev.active) {
      prev.active = false;
      prev.ended = Date.now();
      releaseWake();
    }
    const rem = remainingMap(prev);
    const hasRem = Object.values(rem).some((v) => v > 0);
    const carry = hasRem && confirm('ترحيل ما تبقى في الشاحنة إلى اليوم الجديد؟');
    const t = U.dateStr(new Date());
    let key = t;
    let i = 2;
    while (state.days[key]) key = t + '-' + i++;
    state.today = key;
    const nd = day(key);
    if (carry) for (const k in rem) if (rem[k] > 0) nd.loaded[k] = rem[k];
    state.route = [];
    routeInfo = null;
    D.route = EMPTY;
    setSrc('route');
    const keys = Object.keys(state.days).filter((k) => k !== 'demo').sort();
    while (keys.length > 45) delete state.days[keys.shift()];
    save();
    renderAll();
    toast('🌅 بدأ يوم جديد: ' + key);
  }
  function checkRollover() {
    const t = U.dateStr(new Date());
    if (state.today.slice(0, 10) !== t && state.shops.length && confirm('آخر يوم محفوظ هو ' + state.today + '. هل تبدأ يوماً جديداً (' + t + ')؟')) startNewDay();
  }
  function removeDemo() {
    const ids = new Set(state.shops.filter((s) => s.demo).map((s) => s.id));
    state.shops = state.shops.filter((s) => !s.demo);
    state.route = state.route.filter((id) => !ids.has(id));
    delete state.days.demo;
  }
  function loadDemo() {
    const base = pos || (map ? map.getCenter() : { lat: 36.7538, lng: 3.0588 });
    const c = { lat: base.lat, lng: base.lng };
    if (state.shops.some((s) => !s.demo) && !confirm('ستُضاف 5 محلات تجريبية بجانب محلاتك (يمكن حذفها لاحقاً). متابعة؟')) return;
    removeDemo();
    let seed = 7;
    const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
    const names = ['محل النور', 'بقالة السلام', 'سوبرماركت الأمل', 'مخبزة الفجر', 'كشك الورد'];
    const angs = [25, 100, 165, 240, 315];
    const dists = [380, 650, 480, 720, 540];
    const shops = names.map((name, i) => {
      const a = (angs[i] * Math.PI) / 180;
      const usual = {};
      state.products.forEach((p) => {
        if (rnd() < 0.75) usual[p.id] = Math.round(2 + rnd() * 8);
      });
      if (!U.sum(usual) && state.products[0]) usual[state.products[0].id] = 5;
      return {
        id: 'demo' + i,
        demo: true,
        name,
        phone: '',
        address: 'موقع تجريبي',
        note: '',
        usual,
        lat: c.lat + (dists[i] * Math.cos(a)) / 111320,
        lng: c.lng + (dists[i] * Math.sin(a)) / (111320 * Math.cos((c.lat * Math.PI) / 180)),
      };
    });
    state.shops.push(...shops);
    const order = U.orderStops(c, shops.map((s) => ({ id: s.id, lat: s.lat, lng: s.lng })));
    const d = newDay();
    const total = {};
    shops.forEach((s) => {
      for (const k in s.usual) total[k] = (total[k] || 0) + s.usual[k];
    });
    for (const k in total) d.loaded[k] = Math.ceil(total[k] * 1.1);
    let t = Date.now() - 3.2 * 3600e3;
    let cur = { lat: c.lat, lng: c.lng };
    d.started = t;
    d.track.push([Math.round(t), cur.lat, cur.lng]);
    order.forEach((sid, idx) => {
      const s = shops.find((x) => x.id === sid);
      const steps = Math.max(1, Math.round(U.hav(cur, s) / 14));
      for (let k = 1; k <= steps; k++) {
        const jx = (rnd() - 0.5) * 0.000016;
        const jy = (rnd() - 0.5) * 0.000016;
        const lat = cur.lat + ((s.lat - cur.lat) * k) / steps + jy;
        const lng = cur.lng + ((s.lng - cur.lng) * k) / steps + jx;
        t += (14 / 8.3) * 1000;
        d.dist += U.hav({ lat: d.track[d.track.length - 1][1], lng: d.track[d.track.length - 1][2] }, { lat, lng });
        d.track.push([Math.round(t), +lat.toFixed(6), +lng.toFixed(6)]);
      }
      cur = { lat: s.lat, lng: s.lng };
      const items = {};
      for (const k in s.usual) items[k] = idx === 2 ? Math.max(1, Math.floor(s.usual[k] * 0.6)) : s.usual[k];
      d.events.push({ id: uid(), t: Math.round(t + 60000), shopId: s.id, items, paid: Math.round(1000 + rnd() * 4000), note: '' });
      t += 4 * 60000;
      d.track.push([Math.round(t), +cur.lat.toFixed(6), +cur.lng.toFixed(6)]);
    });
    d.ended = t;
    state.days.demo = d;
    save();
    renderAll();
    if (map) fitShops();
    toast('🎬 أُضيفت بيانات تجريبية — جرّب «شغّل» في قسم 4D', 4500);
  }

  /* ================= الأحداث ================= */
  function onBodyClick(ev) {
    const b = ev.target.closest('[data-act]');
    if (!b) return;
    const a = b.dataset.act;
    const id = b.dataset.id;
    if (a === 'filter') {
      shopFilter = b.dataset.v;
      renderBody();
    } else if (a === 'shop') openShop(id);
    else if (a === 'fly') {
      ev.stopPropagation();
      closeSheet();
      flyToShop(id);
    } else if (a === 'addShop') startPick('new');
    else if (a === 'plan') planRoute(true);
    else if (a === 'refreshRoute') planRoute(false);
    else if (a === 'up') moveStop(id, -1);
    else if (a === 'down') moveStop(id, 1);
    else if (a === 'trip') toggleTrip();
    else if (a === 'ld') {
      const d = day();
      d.loaded[id] = Math.max(0, U.round2((+d.loaded[id] || 0) + +b.dataset.d));
      save();
      afterChange();
    } else if (a === 'loadByOrders') {
      const d = day();
      const o = ordersAll(d);
      for (const k in o) d.loaded[k] = Math.max(+d.loaded[k] || 0, U.round2(o[k]));
      save();
      afterChange();
      toast('تم تحميل ما يكفي لطلبيات اليوم ✅');
    } else if (a === 'addProduct') openProductForm(null);
    else if (a === 'editProduct') openProductForm(id);
    else if (a === 'replay') {
      const k = $('#replayDay') && $('#replayDay').value;
      if (k) startReplay(k);
    } else if (a === 'share') {
      const text = summaryText();
      if (navigator.share) navigator.share({ text }).catch(() => {});
      else window.open('https://wa.me/?text=' + encodeURIComponent(text), '_blank');
    } else if (a === 'csv') download('delivery-' + state.today + '.csv', U.toCSV(csvRows([state.today])));
    else if (a === 'csvAll') download('delivery-all.csv', U.toCSV(csvRows(Object.keys(state.days).filter((k) => k !== 'demo').sort())));
    else if (a === 'newDay') {
      if (confirm('بدء يوم جديد؟ سيُحفظ اليوم الحالي في الأرشيف.')) startNewDay();
    } else if (a === 'backup') download('delivery-backup-' + U.dateStr(new Date()) + '.json', JSON.stringify(state), 'application/json');
    else if (a === 'restore') {
      const inp = document.createElement('input');
      inp.type = 'file';
      inp.accept = 'application/json,.json';
      inp.onchange = () => {
        const f = inp.files[0];
        if (!f) return;
        const r = new FileReader();
        r.onload = () => {
          try {
            const s = JSON.parse(r.result);
            if (!Array.isArray(s.shops) || !Array.isArray(s.products) || typeof s.days !== 'object') throw new Error('bad');
            if (!confirm('سيتم استبدال كل البيانات الحالية بالنسخة الاحتياطية. متابعة؟')) return;
            state = Object.assign(fresh(), s);
            flush();
            location.reload();
          } catch (e) {
            toast('الملف غير صالح');
          }
        };
        r.readAsText(f);
      };
      inp.click();
    } else if (a === 'demo') loadDemo();
    else if (a === 'delDemo') {
      removeDemo();
      save();
      afterChange();
      toast('تم حذف البيانات التجريبية');
    } else if (a === 'wipe') {
      if (confirm('مسح كل المحلات والسجلات من هذا الجهاز؟ لا يمكن التراجع.') && confirm('تأكيد أخير: هل صدّرت نسخة احتياطية؟')) {
        localStorage.removeItem(KEY);
        localStorage.removeItem(VIEW_KEY);
        location.reload();
      }
    }
  }
  function onBodyChange(ev) {
    const t = ev.target;
    const bind = t.dataset && t.dataset.bind;
    if (!bind) return;
    if (bind === 'loaded') {
      const v = Math.max(0, parseFloat(t.value) || 0);
      day().loaded[t.dataset.id] = U.round2(v);
      save();
      afterChange();
    } else if (bind === 'radius') {
      state.settings.radius = +t.value;
      save();
    } else if (bind === 'voice') {
      state.settings.voice = t.checked;
      save();
    }
  }

  function bindUI() {
    $('#sheetBody').addEventListener('click', onBodyClick);
    $('#sheetBody').addEventListener('change', onBodyChange);
    $('#sheetBody').addEventListener('input', (ev) => {
      if (ev.target.dataset && ev.target.dataset.bind === 'radius') $('#radiusVal').textContent = ev.target.value;
    });
    $('#peek').addEventListener('click', (ev) => {
      const b = ev.target.closest('[data-act]');
      if (!b) return;
      const s = shopById(b.dataset.id);
      if (!s) return;
      if (b.dataset.act === 'peekNav') window.open(gmapsUrl(s), '_blank');
      else openDelivery(s.id);
    });
    $('#tabs').addEventListener('click', (ev) => {
      const b = ev.target.closest('button[data-tab]');
      if (!b) return;
      if (sheetOpen && tab === b.dataset.tab) return closeSheet();
      tab = b.dataset.tab;
      if (!sheetOpen) openSheet();
      renderTabs();
      renderBody();
    });
    // سحب المقبض
    const h = $('#sheetHandle');
    let y0 = null;
    h.addEventListener('pointerdown', (e) => (y0 = e.clientY));
    h.addEventListener('pointerup', (e) => {
      if (y0 == null) return;
      const dy = e.clientY - y0;
      y0 = null;
      if (dy > 35) closeSheet();
      else if (dy < -35) openSheet();
      else sheetOpen ? closeSheet() : openSheet();
      renderTabs();
    });
    $('#stockMini').addEventListener('click', () => {
      tab = 'stock';
      openSheet();
      renderTabs();
    });
    // أزرار الخريطة
    $('#fabFollow').addEventListener('click', () => setFollow(!follow));
    $('#fab3d').addEventListener('click', () => map && map.easeTo({ pitch: map.getPitch() > 10 ? 0 : 60, duration: 600 }));
    $('#fabLocate').addEventListener('click', () => {
      if (!pos) {
        startGPS();
        return toast('ننتظر إشارة GPS…');
      }
      setFollow(false);
      if (map) map.flyTo({ center: [pos.lng, pos.lat], zoom: Math.max(map.getZoom(), 16), duration: 800 });
    });
    $('#fabLayers').addEventListener('click', () => {
      if (!map) return;
      state.settings.style = state.settings.style === 'sat' ? 'streets' : 'sat';
      styleLoadedOnce = true; // لا نريد الرجوع التلقائي لـ OSM هنا
      map.setStyle(styleFor(state.settings.style), { diff: false });
      $('#fabLayers').textContent = state.settings.style === 'sat' ? '🗺️' : '🛰️';
      save();
    });
    $('#fabLayers').textContent = state.settings.style === 'sat' ? '🗺️' : '🛰️';
    // البحث
    $('#btnSearch').addEventListener('click', () => {
      const box = $('#searchBox');
      box.classList.toggle('hidden');
      if (!box.classList.contains('hidden')) {
        $('#searchInput').value = '';
        renderSearch('');
        $('#searchInput').focus();
      }
    });
    $('#searchInput').addEventListener('input', (e) => renderSearch(e.target.value));
    $('#searchResults').addEventListener('click', (e) => {
      const r = e.target.closest('[data-id]');
      if (!r) return;
      $('#searchBox').classList.add('hidden');
      closeSheet();
      flyToShop(r.dataset.id);
      openShop(r.dataset.id);
    });
    // اختيار الموقع
    $('#pickBar').addEventListener('click', (e) => {
      const b = e.target.closest('[data-pick]');
      if (b) onPick(b.dataset.pick);
    });
    bindReplayBar();
    setInterval(() => {
      if (sheetOpen && (tab === 'shops' || tab === 'route') && !document.activeElement.closest('#sheetBody') && !replay.active) renderSheet();
    }, 15000);
  }
  function renderSearch(q) {
    q = q.trim().toLowerCase();
    const list = state.shops.filter((s) => !q || (s.name + ' ' + (s.address || '')).toLowerCase().includes(q)).slice(0, 12);
    $('#searchResults').innerHTML =
      list.map((s) => `<div class="sr" data-id="${s.id}"><b>${esc(s.name)}</b><small>${pos ? U.fmtDist(U.hav(pos, s)) : ''}</small></div>`).join('') || '<div class="sr"><small>لا نتائج</small></div>';
  }

  /* ================= التشغيل ================= */
  bindUI();
  checkRollover();
  renderAll();
  initMap();
  if (day().active) requestWake();
  if ('serviceWorker' in navigator && location.protocol.startsWith('http')) navigator.serviceWorker.register('sw.js').catch(() => {});
  window.__dgps = { get state() { return state; }, openShop, openDelivery, startReplay, planRoute, loadDemo, get pos() { return pos; } };
})();
