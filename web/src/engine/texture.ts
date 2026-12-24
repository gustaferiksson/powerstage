type TextureOptions = {
  isSrgb?: boolean;
  isRepeating?: boolean;
  isFlipped?: boolean;
  isPremultiplied?: boolean;
  anisotropy?: number;
  repeat?: [number, number];
};

export class Texture {
  readonly image: HTMLImageElement | HTMLCanvasElement;
  readonly options: Required<TextureOptions>;
  freeGpu: (() => void) | null = null;

  constructor(image: HTMLImageElement | HTMLCanvasElement, options: TextureOptions = {}) {
    this.image = image;
    this.options = { isSrgb: false, isRepeating: false, isFlipped: true, isPremultiplied: false, anisotropy: 1, repeat: [1, 1], ...options };
  }

  dispose() {
    this.freeGpu?.();
    this.freeGpu = null;
  }
}

export const loadImage = async (url: string) => {
  const image = new Image();
  image.src = url;
  await image.decode();
  return image;
};
