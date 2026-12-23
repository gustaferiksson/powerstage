
const context = new Proxy({}, { get: (_t, key) => key === 'createImageData' ? (w: number, h: number) => ({ data: new Uint8ClampedArray(w * h * 4) }) : key === 'canvas' ? { width: 1, height: 1 } : () => context, set: () => true }) as any;
const g = globalThis as any;
g.document = { createElement: () => ({ width: 0, height: 0, getContext: () => context }) };
g.Image = class { src = ''; async decode() {} };
const realFetch = g.fetch; g.fetch = async (url: any) => new Response(Bun.file(String(url)));
g.URL.createObjectURL = () => 'blob:'; g.URL.revokeObjectURL = () => {};
