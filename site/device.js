// The handheld, drawn in SVG: 1 unit = 0.1 mm of a 81.3 × 134.6 mm case with
// a 3" 4:3 screen. Used by the landing page and by the film (video/).
// helmaDevice({screen}) returns the markup; the screen is an <image> with
// id "hd-screen" (610 × 457.5 at 101.5, 150), and every control is a
// <g class="hd-btn" data-key="up|down|left|right|a|b|x|y|start|select">.
(function () {
  const BODY =
    'M40,0 H773 a40,40 0 0 1 40,40 V1216 a130,130 0 0 1 -130,130 H40 a40,40 0 0 1 -40,-40 V40 a40,40 0 0 1 40,-40 z';
  const LENS =
    'M74,92 H739 a22,22 0 0 1 22,22 V566 a92,92 0 0 1 -92,92 H74 a22,22 0 0 1 -22,-22 V114 a22,22 0 0 1 22,-22 z';

  function faceButton(key, cx, cy, fill, dark) {
    return `
    <circle cx="${cx}" cy="${cy + 3}" r="52" fill="url(#hd-well)"/>
    <g class="hd-btn" data-key="${key}" tabindex="-1">
      <circle cx="${cx}" cy="${cy + 7}" r="44" fill="${dark}"/>
      <g class="hd-cap">
        <circle cx="${cx}" cy="${cy}" r="44" fill="${fill}"/>
        <circle cx="${cx}" cy="${cy}" r="44" fill="url(#hd-dome)"/>
        <ellipse cx="${cx - 12}" cy="${cy - 18}" rx="20" ry="11" fill="#fff" opacity=".16" transform="rotate(-28 ${cx - 12} ${cy - 18})"/>
        <text x="${cx}" y="${cy + 13}" text-anchor="middle" class="hd-letter">${key.toUpperCase()}</text>
      </g>
    </g>`;
  }

  function pill(key, cx, cy, label) {
    return `
    <g transform="rotate(-26 ${cx} ${cy})">
      <rect x="${cx - 49}" y="${cy - 17}" width="98" height="38" rx="19" fill="url(#hd-well)"/>
      <g class="hd-btn" data-key="${key}" tabindex="-1">
        <rect x="${cx - 42}" y="${cy - 9}" width="84" height="26" rx="13" fill="#4f4c49"/>
        <g class="hd-cap">
          <rect x="${cx - 42}" y="${cy - 13}" width="84" height="26" rx="13" fill="#7d7a75"/>
          <rect x="${cx - 36}" y="${cy - 11}" width="72" height="8" rx="4" fill="#fff" opacity=".18"/>
        </g>
      </g>
      <text x="${cx}" y="${cy + 46}" text-anchor="middle" class="hd-tiny">${label}</text>
    </g>`;
  }

  function dpad() {
    const cx = 200, cy = 905, w = 78, l = 118;
    const arm = (key, x, y, ww, hh, tri) => `
      <g class="hd-btn hd-arm" data-key="${key}" tabindex="-1">
        <rect x="${x}" y="${y}" width="${ww}" height="${hh}" fill="transparent"/>
        <path d="${tri}" fill="#000" opacity=".38"/>
      </g>`;
    const cross = `M${cx - w / 2},${cy - l} h${w} a9,9 0 0 1 9,9 v${l - w / 2 - 9} h${l - w / 2 - 9} a9,9 0 0 1 9,9 v${w - 18} a9,9 0 0 1 -9,9 h-${l - w / 2 - 9} v${l - w / 2 - 9} a9,9 0 0 1 -9,9 h-${w} a9,9 0 0 1 -9,-9 v-${l - w / 2 - 9} h-${l - w / 2 - 9} a9,9 0 0 1 -9,-9 v-${w - 18} a9,9 0 0 1 9,-9 h${l - w / 2 - 9} v-${l - w / 2 - 9} a9,9 0 0 1 9,-9 z`;
    return `
    <circle cx="${cx}" cy="${cy + 3}" r="146" fill="url(#hd-well)"/>
    <g class="hd-dpad">
      <path d="${cross}" fill="#141416" transform="translate(0 8)"/>
      <g class="hd-cross">
        <path d="${cross}" fill="url(#hd-rubber)"/>
        <path d="${cross}" fill="none" stroke="#fff" stroke-opacity=".12" stroke-width="2"/>
        <circle cx="${cx}" cy="${cy}" r="26" fill="url(#hd-dimple)"/>
        ${arm('up', cx - w / 2, cy - l, w, l - w / 2, `M${cx},${cy - l + 18} l15,22 h-30 z`)}
        ${arm('down', cx - w / 2, cy + w / 2, w, l - w / 2, `M${cx},${cy + l - 18} l15,-22 h-30 z`)}
        ${arm('left', cx - l, cy - w / 2, l - w / 2, w, `M${cx - l + 18},${cy} l22,-15 v30 z`)}
        ${arm('right', cx + w / 2, cy - w / 2, l - w / 2, w, `M${cx + l - 18},${cy} l-22,-15 v30 z`)}
      </g>
    </g>`;
  }

  function speaker() {
    let s = '';
    for (let i = 0; i < 6; i++) {
      const x = 548 + i * 34;
      s += `<rect x="${x}" y="1118" width="17" height="${118 + (i < 3 ? i * 12 : (5 - i) * 12)}" rx="8.5" fill="url(#hd-slot)" transform="translate(0 ${i < 3 ? -i * 6 : -(5 - i) * 6})"/>`;
    }
    return `<g transform="rotate(-28 640 1180)">${s}</g>`;
  }

  window.helmaDevice = function (opts) {
    const o = Object.assign({ screen: '', stripeA: '#f26b1d', stripeB: '#1a8f8a', id: 'hd' }, opts);
    return `
<svg class="hd" viewBox="-30 -20 873 1420" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="A grey handheld with a screen, a D-pad and four buttons, showing Helma">
  <defs>
    <linearGradient id="hd-shell" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#e4e0d8"/><stop offset=".5" stop-color="#d3cec5"/><stop offset="1" stop-color="#b9b3a9"/>
    </linearGradient>
    <linearGradient id="hd-edge" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#fff" stop-opacity=".9"/><stop offset=".45" stop-color="#fff" stop-opacity="0"/>
      <stop offset=".6" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".35"/>
    </linearGradient>
    <linearGradient id="hd-lens" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#4a4b57"/><stop offset="1" stop-color="#2c2d36"/>
    </linearGradient>
    <radialGradient id="hd-well" cx=".5" cy=".42" r=".55">
      <stop offset=".8" stop-color="#a9a399"/><stop offset=".93" stop-color="#bdb7ad"/><stop offset="1" stop-color="#d3cec5" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="hd-dome" cx=".38" cy=".3" r=".8">
      <stop offset="0" stop-color="#fff" stop-opacity=".28"/><stop offset=".55" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".3"/>
    </radialGradient>
    <linearGradient id="hd-rubber" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#3d3d43"/><stop offset="1" stop-color="#232327"/>
    </linearGradient>
    <radialGradient id="hd-dimple" cx=".5" cy=".6" r=".6">
      <stop offset="0" stop-color="#3a3a40"/><stop offset="1" stop-color="#1c1c20"/>
    </radialGradient>
    <linearGradient id="hd-slot" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#4f4a43"/><stop offset=".72" stop-color="#6f6a61"/><stop offset=".9" stop-color="#8d877d"/><stop offset="1" stop-color="#f3efe7"/>
    </linearGradient>
    <linearGradient id="hd-glare" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#fff" stop-opacity=".16"/><stop offset=".32" stop-color="#fff" stop-opacity=".03"/><stop offset=".33" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
    <filter id="hd-soft" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="14"/></filter>
    <clipPath id="hd-screenclip"><rect x="101.5" y="150" width="610" height="457.5" rx="5"/></clipPath>
    <clipPath id="hd-bodyclip"><path d="${BODY}"/></clipPath>
  </defs>

  <path d="${BODY}" fill="#000" opacity=".45" filter="url(#hd-soft)" transform="translate(10 26)"/>
  <path d="${BODY}" fill="#8f897f" transform="translate(0 9)"/>
  <path d="${BODY}" fill="url(#hd-shell)"/>
  <g clip-path="url(#hd-bodyclip)">
    <path d="${BODY}" fill="none" stroke="url(#hd-edge)" stroke-width="10"/>
    <path d="M0,50 H813" stroke="#000" stroke-opacity=".16" stroke-width="3"/>
    <path d="M0,53 H813" stroke="#fff" stroke-opacity=".5" stroke-width="2"/>
    <path d="M62,0 V50 M751,0 V50" stroke="#000" stroke-opacity=".14" stroke-width="3"/>
  </g>

  <path d="${LENS}" fill="#000" opacity=".3" transform="translate(0 4)"/>
  <path d="${LENS}" fill="url(#hd-lens)"/>
  <path d="${LENS}" fill="none" stroke="#fff" stroke-opacity=".1" stroke-width="2"/>
  <path d="M82,121 H731" stroke="${o.stripeA}" stroke-width="5" stroke-linecap="round"/>
  <path d="M82,133 H731" stroke="${o.stripeB}" stroke-width="5" stroke-linecap="round"/>
  <circle cx="76" cy="330" r="7" fill="#ff3b30"/><circle cx="76" cy="330" r="13" fill="#ff3b30" opacity=".25"/>

  <rect x="97.5" y="146" width="618" height="465.5" rx="8" fill="#08080a"/>
  <g clip-path="url(#hd-screenclip)">
    <image id="${o.id}-screen" class="hd-screen" href="${o.screen}" x="101.5" y="150" width="610" height="457.5" preserveAspectRatio="none"/>
    <rect x="101.5" y="150" width="610" height="457.5" fill="url(#hd-glare)" pointer-events="none"/>
  </g>

  <text x="100" y="738" class="hd-brand">Helma</text>

  ${dpad()}
  ${faceButton('x', 600, 812, '#55555d', '#2f2f35')}
  ${faceButton('y', 512, 900, '#55555d', '#2f2f35')}
  ${faceButton('a', 688, 900, '#9c2f55', '#5f1a33')}
  ${faceButton('b', 600, 988, '#9c2f55', '#5f1a33')}
  ${pill('select', 318, 1150, 'select')}
  ${pill('start', 446, 1150, 'start')}
  ${speaker()}
</svg>`;
  };
})();
