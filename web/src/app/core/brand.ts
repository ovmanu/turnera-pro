import brand from './brand.json';

export interface Brand {
  name: string;
  tagline: string;
  phone: string;
  address: string;
  email: string;
  colors: { primary: string; primaryDark: string; background: string };
}

/** Brand data, bundled at build time (no runtime fetch). Edit brand.json to rebrand. */
export const BRAND: Brand = brand;

/** Sets the brand colors as CSS variables (called once before the app starts, so no flash). */
export function applyBrandColors(root: HTMLElement = document.documentElement): void {
  root.style.setProperty('--color-primary', BRAND.colors.primary);
  root.style.setProperty('--color-heading', BRAND.colors.primaryDark);
  root.style.setProperty('--color-bg', BRAND.colors.background);
}

export function pageTitle(section: string): string {
  return `${BRAND.name} · ${section}`;
}
