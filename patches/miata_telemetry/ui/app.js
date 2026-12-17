/* Vehicle Gauges UI v3 — strict ES5 for Mazda Connect Opera 12 */
(function () {
  var imperial = true;
  var demoMode = window.location.search.indexOf('demo=1') !== -1 || window.location.protocol === 'file:';
  var demoTick = 0;

  function $(id) { return document.getElementById(id); }

  function fmtTemp(c) {
    if (c === null || c === undefined) { return '--'; }
    if (imperial) { return Math.round(c * 9 / 5 + 32) + '\u00B0F'; }
    return Math.round(c) + '\u00B0C';
  }

  function fmtSpd(kph) {
    if (kph === null || kph === undefined) { return '--'; }
    return String(Math.round(imperial ? (kph * 0.621371) : kph));
  }

  function setUnits() {
    var els = document.getElementsByClassName('unit-spd');
    var i;
    for (i = 0; i < els.length; i++) {
      els[i].innerHTML = imperial ? 'MPH' : 'KPH';
    }
    $('btnUnit').innerHTML = imperial ? '\u00B0F / MPH' : '\u00B0C / KPH';
  }

  function render(d) {
    if (!d) { return; }
    var f = d.fast || {};
    var s = d.slow || {};

    // TPMS Pill + SVG wheel colors
    var pill = $('tpmsPill');
    var tireColor = '#22c55e';
    if (s.tpmsStatus === 'LOW') {
      pill.className = 'pill pill-low';
      pill.innerHTML = 'TPMS: LOW';
      tireColor = '#ef4444';
    } else if (s.tpmsStatus === 'FAULT') {
      pill.className = 'pill pill-fault';
      pill.innerHTML = 'TPMS: FAULT';
      tireColor = '#f59e0b';
    } else {
      pill.className = 'pill pill-ok';
      pill.innerHTML = 'TPMS: OK';
    }
    var ids = ['svgFL', 'svgFR', 'svgRL', 'svgRR'];
    var i;
    for (i = 0; i < ids.length; i++) {
      var el = $(ids[i]);
      if (el) { el.setAttribute('fill', tireColor); }
    }

    // 4-Wheel Speeds
    var w = f.wheels || {};
    $('valFL').innerHTML = fmtSpd(w.fl);
    $('valFR').innerHTML = fmtSpd(w.fr);
    $('valRL').innerHTML = fmtSpd(w.rl);
    $('valRR').innerHTML = fmtSpd(w.rr);

    // Steering & Brake
    if (f.steerDeg !== null && f.steerDeg !== undefined) {
      $('valSteer').innerHTML = Math.round(f.steerDeg) + '\u00B0';
      var pct = 50 + (f.steerDeg / 540) * 50;
      if (pct < 5) { pct = 5; }
      if (pct > 95) { pct = 95; }
      $('barSteer').style.left = pct + '%';
    } else {
      $('valSteer').innerHTML = '--\u00B0';
    }

    if (f.brakePressure !== null && f.brakePressure !== undefined) {
      $('valBrake').innerHTML = f.brakePressure;
      $('barBrake').style.width = Math.min(100, Math.round((f.brakePressure / 1000) * 100)) + '%';
    } else {
      $('valBrake').innerHTML = '--';
      $('barBrake').style.width = '0%';
    }

    // Gear, RPM, Throttle
    var g = 'N';
    if (f.neutral === 1) { g = 'N'; }
    else if (f.gear && f.gear >= 1 && f.gear <= 6) { g = String(f.gear); }
    $('valGear').innerHTML = g;

    if (f.rpm !== null && f.rpm !== undefined) {
      $('valRpm').innerHTML = f.rpm;
      $('barRpm').style.width = Math.min(100, Math.round((f.rpm / 7500) * 100)) + '%';
    } else {
      $('valRpm').innerHTML = '--';
      $('barRpm').style.width = '0%';
    }

    if (f.throttlePct !== null && f.throttlePct !== undefined) {
      $('valThr').innerHTML = f.throttlePct + '%';
      $('barThr').style.width = Math.min(100, f.throttlePct) + '%';
    } else {
      $('valThr').innerHTML = '--%';
      $('barThr').style.width = '0%';
    }

    // G-Meter (+/- 1.2G mapped to +/- 70px from center 79px)
    var lat = (f.latG !== null && f.latG !== undefined) ? f.latG : 0;
    var lon = (f.lonG !== null && f.lonG !== undefined) ? f.lonG : 0;
    $('valLatG').innerHTML = lat.toFixed(2);
    $('valLonG').innerHTML = lon.toFixed(2);
    $('valYaw').innerHTML = (f.yawRate !== null && f.yawRate !== undefined) ? f.yawRate : '--';
    var gx = Math.max(-1.2, Math.min(1.2, lat)) / 1.2 * 70;
    var gy = Math.max(-1.2, Math.min(1.2, lon)) / 1.2 * 70;
    $('gDot').style.left = Math.round(79 + gx) + 'px';
    $('gDot').style.top = Math.round(79 - gy) + 'px';

    // Temps
    var cEl = $('valCoolant');
    cEl.innerHTML = fmtTemp(s.coolantC);
    if (s.coolantC !== null && s.coolantC !== undefined) {
      if (s.coolantC < 65) { cEl.className = 'v-big temp-cold'; }
      else if (s.coolantC > 102) { cEl.className = 'v-big temp-hot'; }
      else { cEl.className = 'v-big temp-ok'; }
    }
    $('valIntake').innerHTML = fmtTemp(s.intakeC);
    $('valOutside').innerHTML = fmtTemp(s.outsideC);

    // Engine Load, Fuel, Oil
    if (f.loadPct !== null && f.loadPct !== undefined) {
      $('valLoad').innerHTML = Math.round(f.loadPct) + '%';
      $('barLoad').style.width = Math.min(100, Math.round(f.loadPct)) + '%';
    } else {
      $('valLoad').innerHTML = '--%';
    }

    if (s.fuelPct !== null && s.fuelPct !== undefined) {
      $('valFuel').innerHTML = s.fuelPct + '%';
      $('barFuel').style.width = Math.min(100, s.fuelPct) + '%';
    } else {
      $('valFuel').innerHTML = '--%';
    }

    if (s.oilWarn && s.oilWarn > 0) {
      $('valOil').innerHTML = 'Warning';
      $('valOil').className = 'm-val temp-hot';
    } else if (s.oilLevel !== null && s.oilLevel !== undefined) {
      $('valOil').innerHTML = (100 - s.oilLevel) + '%';
      $('valOil').className = 'm-val temp-ok';
    } else {
      $('valOil').innerHTML = 'OK';
      $('valOil').className = 'm-val temp-ok';
    }

    if (imperial) {
      $('valMpg').innerHTML = (s.avgMpg !== null && s.avgMpg !== undefined) ? (s.avgMpg.toFixed(1) + ' MPG') : '--';
    } else {
      $('valMpg').innerHTML = (s.avgL100 !== null && s.avgL100 !== undefined) ? (s.avgL100.toFixed(1) + ' L/100') : '--';
    }
    $('valPulse').innerHTML = (f.fuelPulse !== null && f.fuelPulse !== undefined) ? f.fuelPulse : '--';
    $('valSlope').innerHTML = (f.slope !== null && f.slope !== undefined) ? f.slope : '--';
  }

  function makeDemoData() {
    demoTick += 0.2;
    var lat = Math.sin(demoTick * 0.7) * 0.65;
    var lon = Math.cos(demoTick * 0.5) * 0.35;
    return {
      fast: {
        rpm: Math.round(3400 + Math.sin(demoTick * 0.4) * 2400),
        throttlePct: lon > 0 ? Math.round(lon * 180) : 0,
        gear: 3,
        neutral: 0,
        steerDeg: lat * 140,
        brakePressure: lon < 0 ? Math.round(-lon * 650) : 0,
        latG: lat,
        lonG: lon,
        wheels: { fl: 74, fr: 72, rl: 73, rr: 71 }
      },
      slow: {
        tpmsStatus: 'OK',
        coolantC: 89,
        intakeC: 31,
        outsideC: 22,
        batterySocPct: 86,
        fuelPct: 68,
        oilLevel: 15,
        oilWarn: 0
      }
    };
  }

  function poll() {
    if (demoMode) { render(makeDemoData()); return; }
    var xhr = new XMLHttpRequest();
    xhr.open('GET', '/api/telemetry?t=' + (new Date().getTime()), true);
    xhr.onreadystatechange = function () {
      if (xhr.readyState === 4 && xhr.status === 200) {
        try { render(JSON.parse(xhr.responseText)); } catch (e) {}
      }
    };
    xhr.send();
  }

  function closeApp() {
    if (window.parent && window.parent !== window) {
      window.parent.postMessage('miataTelemetryClose', '*');
    }
  }

  $('btnBack').addEventListener('click', closeApp, false);
  $('btnUnit').addEventListener('click', function () {
    imperial = !imperial;
    setUnits();
    poll();
  }, false);

  document.addEventListener('keydown', function (e) {
    var code = e.keyCode || e.which;
    if (code === 27 || code === 8) { closeApp(); }
  }, false);

  setUnits();
  poll();
  setInterval(poll, 350);
})();
