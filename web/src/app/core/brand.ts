import brand from './brand.json';

export interface Brand {
  name: string;
  tagline: string;
  phone: string;
  address: string;
  email: string;
  hours: string[];
  colors: { primary: string; primaryDark: string; background: string };
}

/** Brand data, bundled at build time (no runtime fetch). Edit brand.json to rebrand. */
export const BRAND: Brand = brand;

export function pageTitle(section: string): string {
  return `${BRAND.name} · ${section}`;
}
