import { TestBed } from '@angular/core/testing';
import { provideRouter } from '@angular/router';
import { vi } from 'vitest';
import { BookingApi, Service } from '../booking/booking-api';
import { BRAND } from '../core/brand';
import { HomePage } from './home-page';

const services: Service[] = [
  { id: 1, name: 'Masaje relajante', duration_minutes: 45, price: 14000 },
  { id: 2, name: 'Hidratación facial', duration_minutes: 45, price: 12000 },
];

async function render(listServices: () => Promise<Service[]>) {
  TestBed.configureTestingModule({
    imports: [HomePage],
    providers: [provideRouter([]), { provide: BookingApi, useValue: { listServices } }],
  });
  const fixture = TestBed.createComponent(HomePage);
  await fixture.whenStable();
  return { fixture, el: fixture.nativeElement as HTMLElement };
}

describe('HomePage', () => {
  it('lists the catalog and links every call to action to /reservar', async () => {
    const { el } = await render(() => Promise.resolve(services));
    expect(el.textContent).toContain('Masaje relajante');
    expect(el.textContent).toContain(BRAND.hours[0]);
    const links = Array.from(el.querySelectorAll('a'));
    expect(links.length).toBe(3);
    for (const a of links) expect(a.getAttribute('href')).toBe('/reservar');
  });

  it('shows an empty state without services', async () => {
    const { el } = await render(() => Promise.resolve([]));
    expect(el.textContent).toContain('Todavía no hay servicios');
  });

  it('shows an error and retries', async () => {
    const list = vi.fn().mockRejectedValueOnce(new Error('x')).mockResolvedValue(services);
    const { fixture, el } = await render(list);
    expect(el.querySelector('[role=alert]')?.textContent).toContain('No pudimos cargar');
    el.querySelector<HTMLButtonElement>('button')!.click();
    await fixture.whenStable();
    expect(el.textContent).toContain('Hidratación facial');
  });
});
