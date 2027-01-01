import Phaser from 'phaser';

/**
 * Effect and HUD shapes drawn with Canvas 2D at boot. They follow the art's
 * rules: flat cel shading, a dark outline, little glow. Most are white so one
 * texture can be tinted for every element.
 */
type Ctx = CanvasRenderingContext2D;

const TAU = Math.PI * 2;

export function makeTextures(scene: Phaser.Scene): void {
  const canvas = (key: string, w: number, h: number, draw: (c: Ctx) => void) => {
    if (scene.textures.exists(key)) return;
    const t = scene.textures.createCanvas(key, w, h)!;
    t.context.lineJoin = t.context.lineCap = 'round';
    draw(t.context);
    t.refresh();
  };
  const radial = (c: Ctx, r: number, stops: [number, string][]) => {
    const g = c.createRadialGradient(r, r, 0, r, r, r);
    stops.forEach(([o, col]) => g.addColorStop(o, col));
    c.fillStyle = g;
    c.fillRect(0, 0, r * 2, r * 2);
  };

  // ---- light
  canvas('shadow', 128, 128, (c) => radial(c, 64, [[0, 'rgba(8,10,24,.55)'], [0.6, 'rgba(8,10,24,.4)'], [1, 'rgba(8,10,24,0)']]));
  canvas('glow', 128, 128, (c) => radial(c, 64, [[0, 'rgba(255,255,255,1)'], [0.35, 'rgba(255,255,255,.5)'], [1, 'rgba(255,255,255,0)']]));
  canvas('bubble', 200, 200, (c) =>
    radial(c, 100, [[0, 'rgba(255,255,255,.04)'], [0.75, 'rgba(255,255,255,.14)'], [0.93, 'rgba(255,255,255,.6)'], [0.97, 'rgba(255,255,255,.75)'], [1, 'rgba(255,255,255,0)']]));
  canvas('vignette', 480, 270, (c) => {
    const g = c.createRadialGradient(240, 135, 110, 240, 135, 290);
    g.addColorStop(0, 'rgba(255,255,255,0)');
    g.addColorStop(1, 'rgba(255,255,255,.85)');
    c.fillStyle = g;
    c.fillRect(0, 0, 480, 270);
  });
  canvas('ray', 128, 512, (c) => {
    const g = c.createLinearGradient(0, 0, 128, 0);
    g.addColorStop(0, 'rgba(255,255,255,0)');
    g.addColorStop(0.5, 'rgba(255,255,255,.9)');
    g.addColorStop(1, 'rgba(255,255,255,0)');
    c.fillStyle = g;
    c.fillRect(0, 0, 128, 512);
    c.globalCompositeOperation = 'destination-in';
    const v = c.createLinearGradient(0, 0, 0, 512);
    v.addColorStop(0, 'rgba(0,0,0,1)');
    v.addColorStop(1, 'rgba(0,0,0,0)');
    c.fillStyle = v;
    c.fillRect(0, 0, 128, 512);
  });

  // ---- blade trail: a crescent that thickens towards the leading edge
  canvas('slash', 320, 320, (c) => {
    c.translate(160, 160);
    const from = -2.1;
    const to = 1.0;
    const wedge = (r0: number, thick: number, color: string, tail: number) => {
      const n = 48;
      c.beginPath();
      for (let i = 0; i <= n; i++) {
        const k = i / n;
        const a = from + (to - from) * k;
        c.lineTo(Math.cos(a) * r0, Math.sin(a) * r0);
      }
      for (let i = n; i >= 0; i--) {
        const k = i / n;
        const a = from + (to - from) * k;
        const r = r0 - thick * Math.sin(Math.min(1, k * 1.08) * Math.PI * 0.94) * k ** tail;
        c.lineTo(Math.cos(a) * r, Math.sin(a) * r);
      }
      c.fillStyle = color;
      c.fill();
    };
    wedge(150, 62, 'rgba(255,255,255,.35)', 0.5);
    wedge(150, 44, 'rgba(255,255,255,.75)', 0.7);
    wedge(149, 24, 'rgba(255,255,255,1)', 0.9);
  });

  // ---- cartoon impact star
  canvas('impact', 200, 200, (c) => {
    c.translate(100, 100);
    const star = (out: number, inn: number, fill: string, stroke?: string) => {
      const spikes = [1, 0.62, 0.9, 0.55, 1, 0.7, 0.85, 0.58];
      c.beginPath();
      spikes.forEach((s, i) => {
        const a = (i / spikes.length) * TAU - 0.3;
        const b = a + TAU / spikes.length / 2;
        c.lineTo(Math.cos(a) * out * s, Math.sin(a) * out * s);
        c.lineTo(Math.cos(b) * inn, Math.sin(b) * inn);
      });
      c.closePath();
      if (stroke) {
        c.strokeStyle = stroke;
        c.lineWidth = 9;
        c.stroke();
      }
      c.fillStyle = fill;
      c.fill();
    };
    star(88, 34, '#ffb02e', '#7a3410');
    star(70, 25, '#ffe36a');
    star(46, 15, '#ffffff');
  });
  canvas('streak', 128, 20, (c) => {
    c.beginPath();
    c.moveTo(0, 10);
    c.quadraticCurveTo(84, 0, 128, 10);
    c.quadraticCurveTo(84, 20, 0, 10);
    c.fillStyle = '#fff';
    c.fill();
  });
  canvas('chip', 40, 40, (c) => {
    c.beginPath();
    [[8, 10], [26, 5], [35, 20], [24, 34], [7, 27]].forEach(([x, y]) => c.lineTo(x, y));
    c.closePath();
    c.fillStyle = '#fff';
    c.strokeStyle = 'rgba(40,26,20,.9)';
    c.lineWidth = 4;
    c.stroke();
    c.fill();
    c.beginPath();
    [[8, 10], [20, 18], [24, 34], [7, 27]].forEach(([x, y]) => c.lineTo(x, y));
    c.fillStyle = 'rgba(0,0,0,.28)';
    c.fill();
  });

  // ---- outlined puff for dust, smoke and fire
  canvas('puff', 128, 128, (c) => {
    const blobs = [[64, 62, 34], [38, 72, 24], [90, 72, 24], [50, 44, 22], [80, 44, 22], [64, 84, 26]];
    const blob = (grow: number, dx: number, dy: number) => {
      c.beginPath();
      for (const [x, y, r] of blobs) {
        c.moveTo(x + dx + r + grow, y + dy);
        c.arc(x + dx, y + dy, r + grow, 0, TAU);
      }
      c.fill();
    };
    c.fillStyle = 'rgba(52,38,34,.55)';
    blob(4, 0, 0);
    c.fillStyle = '#c9c4c2';
    blob(0, 0, 0);
    c.save();
    c.beginPath();
    for (const [x, y, r] of blobs) {
      c.moveTo(x + r, y);
      c.arc(x, y, r, 0, TAU);
    }
    c.clip();
    c.fillStyle = '#ffffff';
    blob(-2, -7, -9);
    c.restore();
  });
  // magic bolt: tintable body with a dark rim, hot core and a four-point twinkle
  canvas('orb', 96, 96, (c) => {
    c.translate(48, 48);
    const disc = (r: number, fill: string, x = 0, y = 0) => {
      c.beginPath();
      c.arc(x, y, r, 0, TAU);
      c.fillStyle = fill;
      c.fill();
    };
    disc(33, 'rgba(24,16,40,.85)');
    disc(28, '#8f8f8f');
    disc(25, '#d6d6d6', -2, -2);
    disc(17, '#ffffff', -4, -5);
    c.beginPath();
    for (let i = 0; i < 8; i++) {
      const a = (i / 8) * TAU;
      const r = i % 2 ? 7 : 46;
      c.lineTo(Math.cos(a) * r, Math.sin(a) * r);
    }
    c.closePath();
    c.fillStyle = 'rgba(255,255,255,.95)';
    c.fill();
  });
  canvas('leaf', 32, 20, (c) => {
    c.beginPath();
    c.moveTo(2, 10);
    c.quadraticCurveTo(16, -6, 30, 10);
    c.quadraticCurveTo(16, 24, 2, 10);
    c.fillStyle = '#fff';
    c.fill();
    c.strokeStyle = 'rgba(30,40,20,.5)';
    c.lineWidth = 2;
    c.stroke();
    c.beginPath();
    c.moveTo(4, 10);
    c.lineTo(28, 10);
    c.stroke();
  });
  canvas('flake', 24, 24, (c) => radial(c, 12, [[0, 'rgba(255,255,255,1)'], [0.55, 'rgba(255,255,255,.95)'], [0.8, 'rgba(255,255,255,.25)'], [1, 'rgba(255,255,255,0)']]));
  canvas('scorch', 200, 80, (c) => {
    c.scale(1, 0.4);
    radial(c, 100, [[0, 'rgba(20,10,8,.75)'], [0.55, 'rgba(30,16,10,.5)'], [1, 'rgba(30,16,10,0)']]);
  });

  hud(canvas);
  digits(scene, canvas);
}

function hud(canvas: (key: string, w: number, h: number, draw: (c: Ctx) => void) => void): void {
  const gold = (c: Ctx, y0: number, y1: number) => {
    const g = c.createLinearGradient(0, y0, 0, y1);
    [[0, '#fff0b8'], [0.25, '#e9b94e'], [0.55, '#b87a22'], [0.8, '#f3cf6b'], [1, '#8a5514']].forEach(([o, col]) => g.addColorStop(o as number, col as string));
    return g;
  };
  /** octagonal plate like the painted UI frames */
  const plate = (c: Ctx, x: number, y: number, w: number, h: number, cut: number, fresh = true) => {
    if (fresh) c.beginPath();
    [[x + cut, y], [x + w - cut, y], [x + w, y + cut], [x + w, y + h - cut], [x + w - cut, y + h], [x + cut, y + h], [x, y + h - cut], [x, y + cut]].forEach(([a, b], i) => (i ? c.lineTo(a, b) : c.moveTo(a, b)));
    c.closePath();
  };
  const framed = (c: Ctx, w: number, h: number, top: string, bottom: string, hot: boolean) => {
    plate(c, 3, 3, w - 6, h - 6, 16);
    c.fillStyle = '#0a0c1a';
    c.fill();
    plate(c, 6, 6, w - 12, h - 12, 14);
    c.fillStyle = hot ? '#fff3c0' : gold(c, 6, h - 6);
    c.fill();
    plate(c, 12, 12, w - 24, h - 24, 11);
    c.fillStyle = '#0a0c1a';
    c.fill();
    plate(c, 15, 15, w - 30, h - 30, 10);
    const g = c.createLinearGradient(0, 15, 0, h - 15);
    g.addColorStop(0, top);
    g.addColorStop(1, bottom);
    c.fillStyle = g;
    c.fill();
    plate(c, 17, 17, w - 34, h - 34, 9);
    c.strokeStyle = 'rgba(160,190,255,.22)';
    c.lineWidth = 2;
    c.stroke();
    for (const [x, y] of [[w / 2, 8], [w / 2, h - 8]]) {
      c.save();
      c.translate(x, y);
      c.rotate(Math.PI / 4);
      c.fillStyle = '#0a0c1a';
      c.fillRect(-8, -8, 16, 16);
      c.fillStyle = hot ? '#ffffff' : '#7fd0ff';
      c.fillRect(-5, -5, 10, 10);
      c.restore();
    }
  };
  canvas('hud-card', 304, 184, (c) => framed(c, 304, 184, '#24386f', '#101d47', false));
  canvas('hud-card-on', 304, 184, (c) => framed(c, 304, 184, '#3d62b8', '#1a2f70', true));
  canvas('hud-face', 148, 148, (c) => {
    plate(c, 2, 2, 144, 144, 12);
    plate(c, 11, 11, 126, 126, 9, false); // same path: even-odd leaves the window open
    c.fillStyle = gold(c, 0, 148);
    c.fill('evenodd');
    c.lineWidth = 3;
    c.strokeStyle = '#0a0c1a';
    plate(c, 2, 2, 144, 144, 12);
    c.stroke();
    plate(c, 11, 11, 126, 126, 9);
    c.stroke();
  });
  canvas('hud-base', 64, 200, (c) => {
    const g = c.createLinearGradient(0, 0, 0, 200);
    [[0, '#1b2b5c'], [0.15, '#14224c'], [1, '#080f28']].forEach(([o, col]) => g.addColorStop(o as number, col as string));
    c.fillStyle = g;
    c.fillRect(0, 0, 64, 200);
    c.fillStyle = '#0a0c1a';
    c.fillRect(0, 0, 64, 12);
    c.fillStyle = gold(c, 1, 10);
    c.fillRect(0, 2, 64, 8);
  });
  canvas('hud-ring', 300, 300, (c) => {
    c.translate(150, 150);
    const ring = (r: number, w: number, style: string | CanvasGradient) => {
      c.beginPath();
      c.arc(0, 0, r, 0, TAU);
      c.lineWidth = w;
      c.strokeStyle = style;
      c.stroke();
    };
    ring(128, 42, '#0a0c1a');
    ring(144, 8, gold(c, -148, 148));
    ring(112, 8, gold(c, -116, 116));
    ring(128, 22, '#141a38');
    c.beginPath();
    c.arc(0, 0, 108, 0, TAU);
    const g = c.createRadialGradient(0, -30, 10, 0, 0, 110);
    g.addColorStop(0, '#34509c');
    g.addColorStop(1, '#0c1538');
    c.fillStyle = g;
    c.fill();
    for (let i = 0; i < 4; i++) {
      c.save();
      c.rotate((i * Math.PI) / 2 + Math.PI / 4);
      c.translate(0, -142);
      c.rotate(Math.PI / 4);
      c.fillStyle = '#0a0c1a';
      c.fillRect(-12, -12, 24, 24);
      c.fillStyle = gold(c, -9, 9);
      c.fillRect(-8, -8, 16, 16);
      c.restore();
    }
  });
  canvas('bar-fill', 16, 32, (c) => {
    const g = c.createLinearGradient(0, 0, 0, 32);
    [[0, '#ffffff'], [0.42, '#f4f4f4'], [0.5, '#c8c8c8'], [1, '#8e8e8e']].forEach(([o, col]) => g.addColorStop(o as number, col as string));
    c.fillStyle = g;
    c.fillRect(0, 0, 16, 32);
  });
  canvas('bar-back', 16, 32, (c) => {
    const g = c.createLinearGradient(0, 0, 0, 32);
    g.addColorStop(0, '#05070f');
    g.addColorStop(1, '#232c4a');
    c.fillStyle = g;
    c.fillRect(0, 0, 16, 32);
  });
  canvas('heart', 64, 60, (c) => {
    c.beginPath();
    c.moveTo(32, 56);
    c.bezierCurveTo(-14, 26, 6, -6, 32, 14);
    c.bezierCurveTo(58, -6, 78, 26, 32, 56);
    const g = c.createLinearGradient(0, 4, 0, 56);
    g.addColorStop(0, '#ff6a66');
    g.addColorStop(1, '#c0142a');
    c.fillStyle = g;
    c.strokeStyle = '#3a0810';
    c.lineWidth = 6;
    c.stroke();
    c.fill();
    c.fillStyle = 'rgba(255,255,255,.7)';
    c.beginPath();
    c.ellipse(19, 20, 6, 9, 0.6, 0, 7);
    c.fill();
  });
}

function digits(scene: Phaser.Scene, canvas: (key: string, w: number, h: number, draw: (c: Ctx) => void) => void): void {
  const chars = '0123456789+';
  const [cw, ch] = [68, 96];
  canvas('digits', chars.length * cw, ch, (c) => {
    c.font = '78px "Black Han Sans", sans-serif';
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    const g = c.createLinearGradient(0, 14, 0, 82);
    g.addColorStop(0, '#ffffff');
    g.addColorStop(0.55, '#ffffff');
    g.addColorStop(1, '#c9bfc4');
    [...chars].forEach((s, i) => {
      c.strokeStyle = '#1a0f12';
      c.lineWidth = 16;
      c.strokeText(s, i * cw + cw / 2, ch / 2 + 2);
      c.fillStyle = g;
      c.fillText(s, i * cw + cw / 2, ch / 2 + 2);
    });
  });
  if (!scene.cache.bitmapFont.has('digits'))
    scene.cache.bitmapFont.add('digits', Phaser.GameObjects.RetroFont.Parse(scene, {
      image: 'digits', width: cw, height: ch, chars, charsPerRow: chars.length,
      'offset.x': 0, 'offset.y': 0, 'spacing.x': 0, 'spacing.y': 0, lineSpacing: 0,
    }));
}
