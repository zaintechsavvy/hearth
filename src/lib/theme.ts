export type ThemePreference = "light" | "dark" | "system";

export const ACCENTS = ["neutral", "blue", "violet", "rose", "coral", "orange", "amber", "green"] as const;
export type Accent = (typeof ACCENTS)[number];
export const DEFAULT_ACCENT: Accent = "neutral";

export const PHOTO_WALLPAPERS = ["lake"] as const;
export const STILL_WALLPAPERS = ["studio", "linen", "slate"] as const;
export const MESH_WALLPAPERS = ["graphite", "nightfall", "orchid", "blush"] as const;
export const PRESET_WALLPAPERS = [...PHOTO_WALLPAPERS, ...STILL_WALLPAPERS, ...MESH_WALLPAPERS] as const;
/** Drifting backdrops that were offered once; a device that saved one shows the default instead. */
export const RETIRED_WALLPAPERS = ["aurora", "dusk", "meadow", "midnight", "ember"];
/** `gradient` and `photo` are the person's own, described by `GRADIENT_KEY` and `PHOTO_KEY`. */
export const WALLPAPERS = [...PRESET_WALLPAPERS, "gradient", "photo"] as const;
export type Wallpaper = (typeof WALLPAPERS)[number];
export type PresetWallpaper = (typeof PRESET_WALLPAPERS)[number];
export type MeshWallpaper = (typeof MESH_WALLPAPERS)[number];
export type PhotoWallpaper = (typeof PHOTO_WALLPAPERS)[number];

export type GradientStyle = "smooth" | "flowing";

export interface CustomGradient {
  id: string;
  name: string;
  /** Two or three colours as #rrggbb, top first. */
  colors: string[];
  /** A still top-to-bottom blend, or a slowly moving mesh. Gradients saved before styles existed are flowing. */
  style?: GradientStyle;
  /** 0 holds still, 1 drifts briskly. */
  motion: number;
  /** 0 keeps soft blobs, 1 folds them into swirls. */
  swirl: number;
  /** 0 is smooth, 1 is wavy. */
  distortion: number;
  grain: boolean;
  /** Darken the colours in dark mode so pastel palettes do not glare at night. */
  dimAtNight: boolean;
  /** The darkened colours, worked out when saved so the bootstrap script can paint them before any code loads. */
  night?: string[];
}

export interface PhotoBackground {
  id: string;
  /** Pixels of blur, 0 to 24. */
  blur: number;
  /** 0 to 0.7, how much the photo is darkened or lightened behind the glass. */
  dim: number;
}

/** A photo as the wallpaper paints it, whether one of the person's uploads or a built-in preset. */
export interface ShownPhoto extends PhotoBackground {
  src: string;
}

/** Photos that ship with Hearth. They paint through the same path as an upload, with the dim for each theme fixed. */
export const BUILT_IN_PHOTOS: Record<PhotoWallpaper, { src: string; blur: number; dim: Record<"light" | "dark", number> }> = {
  lake: { src: "/backgrounds/lake.webp", blur: 24, dim: { light: 0, dark: 0.3 } },
};

/** The background as one device saved it for the others; `savedAt` is the server's clock, so the newest wins. */
export interface SyncedBackground {
  wallpaper: Wallpaper;
  gradient: CustomGradient | null;
  gradients: CustomGradient[];
  photo: PhotoBackground | null;
  savedAt: number;
}

export const MAX_GRADIENT_COLORS = 3;
export const GRADIENT_KEY = "hearth-gradient";
export const GRADIENTS_KEY = "hearth-gradients";
export const PHOTO_KEY = "hearth-photo";
/** The colours at the top and bottom of the photo as last shown, so Safari's bars match it from the first paint. */
export const PHOTO_EDGES_KEY = "hearth-photo-edges";

/** Starting points for the gradient studio: one colour each, deep on top and light below. */
export const GRADIENT_SAMPLES: { name: string; colors: [string, string] }[] = [
  { name: "Ocean", colors: ["#0f2a5c", "#7fb2f0"] },
  { name: "Forest", colors: ["#1d3b2a", "#a9c5a0"] },
  { name: "Sunset", colors: ["#9a3412", "#fdba74"] },
];

export const DEFAULT_GRADIENT: CustomGradient = {
  id: "default", name: GRADIENT_SAMPLES[0].name, colors: GRADIENT_SAMPLES[0].colors, style: "smooth", motion: 0.25, swirl: 0.15, distortion: 0.5, grain: false, dimAtNight: true,
};
export const DEFAULT_WALLPAPER: Wallpaper = "lake";
/** The landing and sign-in pages, which show the Lake in their screenshots, sit on a neutral backdrop instead. */
export const PLAIN_WALLPAPER: Wallpaper = "studio";

export const isMesh = (wallpaper: Wallpaper): wallpaper is MeshWallpaper => (MESH_WALLPAPERS as readonly string[]).includes(wallpaper);
export const isBuiltInPhoto = (wallpaper: Wallpaper): wallpaper is PhotoWallpaper => (PHOTO_WALLPAPERS as readonly string[]).includes(wallpaper);
export const shownPhoto = (wallpaper: Wallpaper, photo: PhotoBackground | null, theme: "light" | "dark"): ShownPhoto | null => {
  if (isBuiltInPhoto(wallpaper)) {
    const { src, blur, dim } = BUILT_IN_PHOTOS[wallpaper];
    return { id: wallpaper, src, blur, dim: dim[theme] };
  }
  return wallpaper === "photo" && photo ? { ...photo, src: `/api/backgrounds/${photo.id}` } : null;
};
/** The backdrop actually shown: a retired one becomes the default, and a drifting one is dark mode only. */
export const shownWallpaper = (wallpaper: string, theme: "light" | "dark"): Wallpaper =>
  !(WALLPAPERS as readonly string[]).includes(wallpaper) ? DEFAULT_WALLPAPER : isMesh(wallpaper as Wallpaper) && theme === "light" ? DEFAULT_WALLPAPER : wallpaper as Wallpaper;

/** Drifting backdrops, for dark mode only: mostly charcoal, with a wide spread from near black to a light charcoal and, in all but Graphite, a quiet tint. */
export const MESH_PALETTES: Record<MeshWallpaper, string[]> = {
  graphite: ["#060709", "#2b2f37", "#525863", "#14161a"],
  nightfall: ["#06080e", "#1b2740", "#3d5682", "#0f1420"],
  orchid: ["#09070f", "#272038", "#54457a", "#15111f"],
  blush: ["#0c0809", "#33202a", "#6e4459", "#171013"],
};

export const WALLPAPER_LABELS: Record<PresetWallpaper, { name: string; note: string }> = {
  lake: { name: "Lake", note: "Dusk over the water" },
  studio: { name: "Studio", note: "Neutral grey" },
  linen: { name: "Linen", note: "Warm stone" },
  slate: { name: "Slate", note: "Cool blue grey" },
  graphite: { name: "Graphite", note: "Drifting charcoal" },
  nightfall: { name: "Nightfall", note: "Drifting blue" },
  orchid: { name: "Orchid", note: "Drifting violet" },
  blush: { name: "Blush", note: "Drifting rose" },
};

export const THEME_KEY = "hearth-theme";
export const ACCENT_KEY = "hearth-accent";
export const WALLPAPER_KEY = "hearth-wallpaper";
export const GLASS_KEY = "hearth-glass";
/** How see-through resting tiles are, 0.1 to 1, when the person sets it; otherwise the tile style decides. */
export const TILE_OPACITY_KEY = "hearth-tile-opacity";
export const GLASS_LEVELS = ["frosted", "clear", "solid"] as const;
export type GlassLevel = (typeof GLASS_LEVELS)[number];

/** Runs before first paint so the page never flashes the wrong theme or backdrop. Keep it dependency free. */
export const THEME_BOOTSTRAP = `(()=>{try{var r=document.documentElement,s=localStorage,p=s.getItem("${THEME_KEY}")||"system",demo=/^\\/demo(\\/|$)/.test(location.pathname),d=demo||p==="dark"||(p==="system"&&matchMedia("(prefers-color-scheme: dark)").matches);r.dataset.theme=d?"dark":"light";var a=s.getItem("${ACCENT_KEY}");if(a)r.dataset.accent=a;var gl=demo?"frosted":s.getItem("${GLASS_KEY}");if(gl)r.dataset.glass=gl;var to=demo?.15:+s.getItem("${TILE_OPACITY_KEY}");if(to>0&&to<=1)r.style.setProperty("--tile-opacity",String(to));var w=demo?"lake":/^\\/(sign-in|sign-up|setup|welcome)?(\\/|$)/.test(location.pathname)?"${PLAIN_WALLPAPER}":s.getItem("${WALLPAPER_KEY}");if(!w||${JSON.stringify(RETIRED_WALLPAPERS)}.indexOf(w)>=0||!d&&${JSON.stringify(MESH_WALLPAPERS)}.indexOf(w)>=0)w="${DEFAULT_WALLPAPER}";r.dataset.wallpaper=w;delete r.dataset.photo;delete r.dataset.backdrop;var b=${JSON.stringify(BUILT_IN_PHOTOS)}[w];if(b&&b.src){r.dataset.photo="";r.dataset.backdrop="dark";r.style.setProperty("--photo","url("+b.src+")");r.style.setProperty("--photo-blur",b.blur+"px");r.style.setProperty("--photo-dim",String(b.dim[d?"dark":"light"]))}if(w==="gradient"){var g=JSON.parse(s.getItem("${GRADIENT_KEY}")||"null");var c=g&&(d&&g.dimAtNight&&g.night||g.colors);if(c&&c.length){for(var i=0;i<4;i++)r.style.setProperty("--m"+(i+1),c[i%c.length]);var t=g.style||"flowing",L=function(h){var n=parseInt(h.slice(1),16);return [n>>16,n>>8&255,n&255].map(function(v){v/=255;return v<=.04045?v/12.92:Math.pow((v+.055)/1.055,2.4)}).reduce(function(x,v,j){return x+v*[.2126,.7152,.0722][j]},0)},v=t==="smooth"?L(c[0])*.8+L(c[c.length-1])*.2:c.reduce(function(x,h){return x+L(h)},0)/c.length;r.dataset.gradientStyle=t;r.style.setProperty("--gradient","linear-gradient(180deg,"+c.join(",")+")");r.style.setProperty("--g-last",c[c.length-1]);if(v<.2)r.dataset.backdrop="dark"}}if(w==="photo"){r.dataset.photo="";var f=JSON.parse(s.getItem("${PHOTO_KEY}")||"null");if(f&&/^[\\w-]+$/.test(f.id)){r.style.setProperty("--photo","url(/api/backgrounds/"+f.id+")");r.style.setProperty("--photo-blur",(+f.blur||0)+"px");r.style.setProperty("--photo-dim",String(+f.dim||0));var e=JSON.parse(s.getItem("${PHOTO_EDGES_KEY}")||"null");if(e&&e.id===f.id&&e.dim===(+f.dim||0)&&e.theme===(d?"dark":"light")){r.style.setProperty("--edge-top",e.top);r.style.setProperty("--edge-bottom",e.bottom);r.style.setProperty("--page-floor",e.bottom)}}}}catch(e){}})()`;
