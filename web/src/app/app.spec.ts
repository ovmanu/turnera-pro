import { TestBed } from '@angular/core/testing';
import { App } from './app';
import { BRAND, pageTitle } from './core/brand';
import { routes } from './app.routes';

describe('App', () => {
  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [App],
    }).compileComponents();
  });

  it('should create the app', () => {
    const fixture = TestBed.createComponent(App);
    const app = fixture.componentInstance;
    expect(app).toBeTruthy();
  });

  it('should render title', async () => {
    const fixture = TestBed.createComponent(App);
    await fixture.whenStable();
    const compiled = fixture.nativeElement as HTMLElement;
    expect(compiled.querySelector('h1')?.textContent).toBe(BRAND.name);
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
    expect(BRAND.hours.length).toBeGreaterThan(0);
    expect(BRAND.colors.primary).toMatch(/^#[0-9A-Fa-f]{6}$/);
  });
});
