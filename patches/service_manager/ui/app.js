/* Service Manager UI — strict ES5 for Mazda Connect Opera 12
 * Supports touchscreen + full rotary commander knob (cw=77, ccw=78, press=13, back=8).
 */
(function () {
  var demoMode = window.location.search.indexOf('demo=1') !== -1 || window.location.protocol === 'file:';
  var groups = [];
  // Focusable items: 0..groups.length-1 are service rows, then Apply, Restore, Back
  var focusIdx = 0;
  var busy = false;

  function $(id) { return document.getElementById(id); }

  function setStatus(msg) {
    $('statusBar').innerHTML = msg;
  }

  function totalItems() {
    return groups.length + 3; // + Apply, Restore, Back
  }

  function makeDemoGroups() {
    return [
      { id: 'vehicle_gauges',    label: 'Vehicle Gauges Data',       enabled: true },
      { id: 'fuel_economy',      label: 'Fuel Economy Monitor',      enabled: true },
      { id: 'warning_guidance',  label: 'Warning Guidance',          enabled: true },
      { id: 'android_auto',      label: 'Android Auto',              enabled: false },
      { id: 'usb_music',         label: 'USB Music Browser',         enabled: false },
      { id: 'siriusxm',          label: 'SiriusXM Satellite Radio',  enabled: false },
      { id: 'navigation',        label: 'Built-in Navigation',       enabled: false },
      { id: 'hd_traffic',        label: 'HD Traffic',                enabled: false },
      { id: 'gracenote',         label: 'Gracenote Music DB',        enabled: false },
      { id: 'voice_recognition', label: 'Voice Recognition / TTS',   enabled: false },
      { id: 'sms',               label: 'Built-in SMS',              enabled: false },
      { id: 'phonebook',         label: 'Built-in Phonebook',        enabled: false },
      { id: 'drive_record',      label: 'Drive Record / i-DM',       enabled: false }
    ];
  }

  function render() {
    var list = $('serviceList');
    list.innerHTML = '';
    var onCount = 0;
    var i;
    for (i = 0; i < groups.length; i++) {
      if (groups[i].enabled) { onCount++; }
      (function (idx) {
        var g = groups[idx];
        var row = document.createElement('div');
        row.className = (idx === focusIdx) ? 'row row-focus' : 'row';

        var lbl = document.createElement('span');
        lbl.className = 'row-label';
        lbl.innerHTML = g.label;

        var badge = document.createElement('span');
        badge.className = g.enabled ? 'row-badge badge-on' : 'row-badge badge-off';
        badge.innerHTML = g.enabled ? 'ON' : 'OFF';

        row.appendChild(lbl);
        row.appendChild(badge);
        row.onclick = function () {
          if (busy) { return; }
          focusIdx = idx;
          g.enabled = !g.enabled;
          render();
        };
        list.appendChild(row);
        if (idx === focusIdx && row.scrollIntoView) {
          row.scrollIntoView(false);
        }
      })(i);
    }

    var n = groups.length;
    $('btnApply').className   = (focusIdx === n)     ? 'btn btn-primary btn-focus'   : 'btn btn-primary';
    $('btnRestore').className = (focusIdx === n + 1) ? 'btn btn-secondary btn-focus' : 'btn btn-secondary';
    $('btnBack').className    = (focusIdx === n + 2) ? 'btn btn-back btn-focus'      : 'btn btn-back';

    $('countInfo').innerHTML = onCount + ' / ' + groups.length + ' optional groups ON';
  }

  function xhrJson(method, path, payload, cb) {
    var req = new XMLHttpRequest();
    req.open(method, path + (path.indexOf('?') === -1 ? '?t=' : '&t=') + (new Date().getTime()), true);
    if (payload !== null) {
      req.setRequestHeader('Content-Type', 'application/json');
    }
    req.onreadystatechange = function () {
      if (req.readyState !== 4) { return; }
      if (req.status >= 200 && req.status < 300) {
        try { cb(null, JSON.parse(req.responseText)); } catch (e) { cb('Invalid JSON response'); }
      } else {
        cb('HTTP ' + req.status);
      }
    };
    req.send(payload !== null ? JSON.stringify(payload) : null);
  }

  function loadStatus() {
    if (demoMode) {
      $('modeBadge').className = 'pill pill-demo';
      $('modeBadge').innerHTML = 'DEMO MODE';
      groups = makeDemoGroups();
      setStatus('Desktop preview — tap rows or use M/N/arrows + Enter.');
      render();
      return;
    }
    busy = true;
    setStatus('Loading current sm_WCP.conf...');
    xhrJson('GET', '/api/status', null, function (err, data) {
      busy = false;
      if (err || !data || !data.ok) {
        setStatus('Load failed: ' + (err || (data && data.error) || 'unknown'));
        return;
      }
      groups = data.groups || [];
      focusIdx = 0;
      setStatus('Rotate knob + press to toggle (or tap). CarPlay & Backup Cam locked ON.');
      render();
    });
  }

  function applyChanges() {
    if (busy || groups.length === 0) { return; }
    if (demoMode) {
      setStatus('DEMO: would write sm_WCP.conf and reboot.');
      return;
    }
    busy = true;
    setStatus('Writing sm_WCP.conf & rebooting...');
    var map = {};
    var i;
    for (i = 0; i < groups.length; i++) {
      map[groups[i].id] = groups[i].enabled ? true : false;
    }
    xhrJson('POST', '/api/apply', { groups: map, reboot: true }, function (err, data) {
      busy = false;
      if (err || !data || !data.ok) {
        setStatus('Apply failed: ' + (err || (data && data.error) || 'unknown'));
        return;
      }
      setStatus('Saved! Rebooting HU...');
    });
  }

  function restoreStock() {
    if (busy) { return; }
    if (demoMode) {
      setStatus('DEMO: would restore stock sm_WCP.conf and reboot.');
      return;
    }
    busy = true;
    setStatus('Restoring stock sm_WCP.conf & rebooting...');
    xhrJson('POST', '/api/restore', { reboot: true }, function (err, data) {
      busy = false;
      if (err || !data || !data.ok) {
        setStatus('Restore failed: ' + (err || (data && data.error) || 'unknown'));
        return;
      }
      setStatus('Stock restored! Rebooting HU...');
    });
  }

  function closeApp() {
    if (window.parent && window.parent !== window) {
      window.parent.postMessage('serviceManagerClose', '*');
    }
  }

  function handleKeyCode(code) {
    var total = totalItems();
    if (code === 78 || code === 38 || code === 37) {
      // Knob CCW (78='N') / Up (38) / Left (37)
      if (total > 0) {
        focusIdx = (focusIdx - 1 + total) % total;
        render();
      }
    } else if (code === 77 || code === 40 || code === 39) {
      // Knob CW (77='M') / Down (40) / Right (39)
      if (total > 0) {
        focusIdx = (focusIdx + 1) % total;
        render();
      }
    } else if (code === 13) {
      // Knob Press / Enter
      if (busy) { return; }
      var n = groups.length;
      if (focusIdx < n && groups[focusIdx]) {
        groups[focusIdx].enabled = !groups[focusIdx].enabled;
        render();
      } else if (focusIdx === n) {
        applyChanges();
      } else if (focusIdx === n + 1) {
        restoreStock();
      } else if (focusIdx === n + 2) {
        closeApp();
      }
    } else if (code === 27 || code === 8) {
      closeApp();
    }
  }

  $('btnBack').addEventListener('click', closeApp, false);
  $('btnApply').addEventListener('click', applyChanges, false);
  $('btnRestore').addEventListener('click', restoreStock, false);

  document.addEventListener('keydown', function (e) {
    var code = e.keyCode || e.which;
    if (code === 77 || code === 78 || code === 37 || code === 38 || code === 39 || code === 40 || code === 13 || code === 27 || code === 8) {
      e.preventDefault();
      handleKeyCode(code);
    }
  }, false);

  // Receive forwarded Mazda Multicontroller knob events from parent systemApp.js
  window.addEventListener('message', function (e) {
    if (e && typeof e.data === 'string' && e.data.indexOf('smKey:') === 0) {
      var code = parseInt(e.data.substring(6), 10);
      if (!isNaN(code)) { handleKeyCode(code); }
    }
  }, false);

  loadStatus();
})();
