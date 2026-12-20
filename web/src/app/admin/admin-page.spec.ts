import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { provideRouter, Router } from '@angular/router';
import { vi } from 'vitest';
import { AuthService, AuthState } from '../core/auth';
import { AdminPage } from './admin-page';
import { AgendaApi, AgendaItem, CancelError } from './agenda-api';

const future = new Date(Date.now() + 3 * 24 * 3600 * 1000).toISOString();
const past = new Date(Date.now() - 3 * 24 * 3600 * 1000).toISOString();

function item(over: Partial<AgendaItem>): AgendaItem {
  return {
    id: 1,
    service_name: 'Corte',
    customer_name: 'Ana',
    customer_phone: '1155551234',
    customer_email: 'ana@example.com',
    starts_at: future,
    ends_at: future,
    status: 'active',
    ...over,
  };
}

describe('AdminPage', () => {
  const state = signal<AuthState>({ kind: 'owner', email: 'o@x.com' });
  let api: { listDay: ReturnType<typeof vi.fn>; cancel: ReturnType<typeof vi.fn> };

  beforeEach(() => {
    state.set({ kind: 'owner', email: 'o@x.com' });
    api = {
      listDay: vi.fn().mockResolvedValue([item({ id: 1 })]),
      cancel: vi.fn().mockResolvedValue(undefined),
    };
    TestBed.configureTestingModule({
      providers: [
        provideRouter([]),
        { provide: AgendaApi, useValue: api },
        { provide: AuthService, useValue: { state, signOut: vi.fn() } },
      ],
    });
  });

  async function create() {
    const fixture = TestBed.createComponent(AdminPage);
    await fixture.whenStable();
    return { fixture, page: fixture.componentInstance, el: fixture.nativeElement as HTMLElement };
  }

  it('loads the agenda of today', async () => {
    const { page, el } = await create();
    expect(api.listDay).toHaveBeenCalledWith(page.date());
    expect(el.textContent).toContain('Ana');
    expect(el.textContent).toContain('Corte');
    expect(el.querySelector('.contact')?.textContent).toContain('ana@example.com');
    expect(el.querySelector('a[href^="mailto:"]')).toBeNull();
  });

  it('does not repeat the owner menu links or sign-out (they live in the header, B21)', async () => {
    const { el } = await create();
    expect(el.querySelector('a[href="/admin/reservar"]')).toBeNull();
    expect(el.querySelector('a[href="/admin/ajustes"]')).toBeNull();
    expect(Array.from(el.querySelectorAll('button')).some((b) => b.textContent === 'Salir')).toBe(
      false,
    );
  });

  it('shows an empty day, and an error with retry', async () => {
    api.listDay.mockResolvedValueOnce([]);
    const { fixture, page, el } = await create();
    expect(el.textContent).toContain('No hay turnos ese día');
    api.listDay.mockRejectedValueOnce(new Error('x'));
    await page.load();
    await fixture.whenStable();
    expect(el.textContent).toContain('No pudimos cargar la agenda');
    await page.load();
    await fixture.whenStable();
    expect(page.state()).toBe('ready');
  });

  it('offers cancellation only for active appointments that have not started', async () => {
    api.listDay.mockResolvedValue([
      item({ id: 1 }),
      item({ id: 2, status: 'cancelled' }),
      item({ id: 3, starts_at: past, ends_at: past }),
    ]);
    const { page, el } = await create();
    const [a, b, c] = page.items();
    expect(page.canCancel(a)).toBe(true);
    expect(page.canCancel(b)).toBe(false);
    expect(page.canCancel(c)).toBe(false);
    expect(el.querySelectorAll('li').length).toBe(3);
    expect(el.textContent).toContain('Cancelado');
    expect(el.querySelectorAll('li button').length).toBe(1);
  });

  it('asks for confirmation, cancels once and re-reads the agenda', async () => {
    const { fixture, page } = await create();
    page.askCancel(1);
    expect(api.cancel).not.toHaveBeenCalled();
    api.listDay.mockResolvedValue([item({ id: 1, status: 'cancelled' })]);
    const first = page.confirmCancel();
    const second = page.confirmCancel();
    await Promise.all([first, second]);
    await fixture.whenStable();
    expect(api.cancel).toHaveBeenCalledTimes(1);
    expect(api.cancel).toHaveBeenCalledWith(1);
    expect(page.items()[0].status).toBe('cancelled');
    expect(page.confirming()).toBeNull();
    expect(page.message()).toBeNull();
  });

  it('dismissing the confirmation does not cancel', async () => {
    const { page } = await create();
    page.askCancel(1);
    page.dismissCancel();
    expect(page.confirming()).toBeNull();
    await page.confirmCancel();
    expect(api.cancel).not.toHaveBeenCalled();
  });

  it('shows the database reason and refreshes when cancelling fails', async () => {
    api.cancel.mockRejectedValueOnce(new CancelError('ALREADY_CANCELLED'));
    const { page } = await create();
    api.listDay.mockClear();
    page.askCancel(1);
    await page.confirmCancel();
    expect(page.message()).toContain('ya estaba cancelado');
    expect(api.listDay).toHaveBeenCalledTimes(1);
    expect(page.cancelling()).toBe(false);
  });

  it('keeps the previous date when the control is cleared', async () => {
    const { page } = await create();
    const before = page.date();
    api.listDay.mockClear();
    page.changeDate('');
    expect(page.date()).toBe(before);
    expect(api.listDay).not.toHaveBeenCalled();
  });

  it('moves a day at a time across month boundaries', async () => {
    const { page } = await create();
    page.changeDate('2030-01-31');
    page.shiftDay(1);
    expect(page.date()).toBe('2030-02-01');
    page.shiftDay(-1);
    expect(page.date()).toBe('2030-01-31');
  });

  it('ignores a slow answer for a previous date', async () => {
    let resolveFirst!: (v: AgendaItem[]) => void;
    api.listDay
      .mockReturnValueOnce(new Promise((r) => (resolveFirst = r)))
      .mockResolvedValueOnce([item({ id: 9, customer_name: 'Nueva' })]);
    const fixture = TestBed.createComponent(AdminPage);
    const page = fixture.componentInstance;
    fixture.detectChanges();
    page.changeDate('2030-01-08');
    await fixture.whenStable();
    resolveFirst([item({ id: 1, customer_name: 'Vieja' })]);
    await fixture.whenStable();
    expect(page.items().map((i) => i.customer_name)).toEqual(['Nueva']);
  });

  it('leaves for /login when the session ends', async () => {
    const navigate = vi.spyOn(TestBed.inject(Router), 'navigate').mockResolvedValue(true);
    await create();
    state.set({ kind: 'signed-out' });
    TestBed.tick();
    expect(navigate).toHaveBeenCalledWith(['/login']);
  });
});
