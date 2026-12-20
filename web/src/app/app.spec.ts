import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { BusinessHoursService } from './core/business-hours';
import { provideRouter } from '@angular/router';
import { vi } from 'vitest';
import { routes } from './app.routes';
import { App } from './app';
import { AuthService, AuthState } from './core/auth';
import { BookingDraftService } from './core/booking-draft';
import { BRAND, pageTitle } from './core/brand';

const fakeHours = {
  state: signal<'loading' | 'ready' | 'error'>('ready'),
  lines: signal(['Lunes a viernes · 09:00–18:00', 'Sábados y domingos · cerrado']),
  today: signal<string | null>('09:00–18:00'),
  load: vi.fn(),
};

function setup(state: AuthState) {
  const auth = { state: signal<AuthState>(state), signOut: vi.fn() };
  TestBed.configureTestingModule({
    imports: [App],
    providers: [
      provideRouter([]),
      { provide: AuthService, useValue: auth },
      { provide: BusinessHoursService, useValue: fakeHours },
    ],
  });
  const fixture = TestBed.createComponent(App);
  return { fixture, el: fixture.nativeElement as HTMLElement, auth };
}

describe('App shell', () => {
  it('renders the brand in the header and the footer', async () => {
    const { fixture, el } = setup({ kind: 'signed-out' });
    await fixture.whenStable();
    expect(el.querySelector('.brand')?.textContent).toContain(BRAND.name);
    expect(el.querySelector('footer')?.textContent).toContain(BRAND.address);
    expect(el.querySelector('footer')?.textContent).toContain('datos ficticios');
  });

  it('shows the public links and no owner menu when signed out', async () => {
    const { fixture, el } = setup({ kind: 'signed-out' });
    await fixture.whenStable();
    const nav = el.querySelector('nav')!.textContent!;
    expect(nav).toContain('Reservar turno');
    expect(nav).toContain('Acceso del dueño');
    expect(nav).not.toContain('Ajustes');
  });

  it('shows the owner menu and signs out for an owner', async () => {
    const { fixture, el, auth } = setup({ kind: 'owner', email: 'o@example.com' });
    await fixture.whenStable();
    const nav = el.querySelector('nav')!;
    for (const label of ['Agenda', 'Reservar por teléfono', 'Ajustes', 'Salir']) {
      expect(nav.textContent).toContain(label);
    }
    const href = (text: string) =>
      Array.from(nav.querySelectorAll('a'))
        .find((a) => a.textContent?.trim() === text)
        ?.getAttribute('href');
    expect(href('Agenda')).toBe('/admin');
    expect(href('Reservar por teléfono')).toBe('/admin/reservar');
    expect(href('Ajustes')).toBe('/admin/ajustes');
    const out = Array.from(nav.querySelectorAll('button')).find((b) => b.textContent === 'Salir')!;
    out.click();
    expect(auth.signOut).toHaveBeenCalled();
  });

  it('toggles the phone menu and keeps aria-expanded in sync', async () => {
    const { fixture, el } = setup({ kind: 'signed-out' });
    await fixture.whenStable();
    const button = el.querySelector<HTMLButtonElement>('.menu-button')!;
    expect(button.getAttribute('aria-expanded')).toBe('false');
    button.click();
    await fixture.whenStable();
    expect(button.getAttribute('aria-expanded')).toBe('true');
    expect(el.querySelector('nav')!.classList).toContain('open');
  });

  it('shows the fixed notice, then the booking summary once a service is chosen', async () => {
    const { fixture, el } = setup({ kind: 'signed-out' });
    await fixture.whenStable();
    const info = () => el.querySelector('.info')!.textContent!;
    expect(info()).toContain('Hoy: 09:00–18:00');
    TestBed.inject(BookingDraftService).set({
      serviceName: 'Masaje relajante',
      date: '2026-12-22',
      slot: null,
    });
    await fixture.whenStable();
    expect(info()).toContain('Tu turno:');
    expect(info()).toContain('Masaje relajante');
  });
});

describe('brand', () => {
  it('builds titles from brand.json', () => {
    expect(pageTitle('Acceso')).toBe(`${BRAND.name} · Acceso`);
  });

  it('uses the brand in every route title', () => {
    const titles = routes.map((r) => r.title).filter((t): t is string => typeof t === 'string');
    expect(titles.length).toBeGreaterThan(0);
    for (const t of titles) expect(t.startsWith(`${BRAND.name} · `)).toBe(true);
  });

  it('has the required brand keys', () => {
    expect(BRAND.name.length).toBeGreaterThan(0);
    expect('hours' in BRAND).toBe(false);
    expect(BRAND.colors.primary).toMatch(/^#[0-9A-Fa-f]{6}$/);
  });
});
