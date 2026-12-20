import { TestBed } from '@angular/core/testing';
import { provideRouter } from '@angular/router';
import { vi } from 'vitest';
import { BusinessHoursService } from '../core/business-hours';
import { SettingsPage } from './settings-page';
import {
  FutureAppointment,
  HoursRow,
  ServiceRow,
  SettingsApi,
  SettingsWriteError,
} from './settings-api';

const svc: ServiceRow = { id: 1, name: 'Corte', duration_minutes: 30, price: 8000, active: true };
const hours: HoursRow[] = [{ weekday: 1, opens_at: '09:00:00', closes_at: '18:00:00' }];

const publicHours = { load: vi.fn() };

describe('SettingsPage', () => {
  let api: Record<string, ReturnType<typeof vi.fn>>;
  let future: FutureAppointment[];

  beforeEach(() => {
    future = [];
    api = {
      listServices: vi.fn().mockResolvedValue([svc]),
      listHours: vi.fn().mockResolvedValue(hours),
      getSlotStep: vi.fn().mockResolvedValue(30),
      listFutureActive: vi.fn(async () => future),
      saveService: vi.fn().mockResolvedValue(undefined),
      setServiceActive: vi.fn().mockResolvedValue(undefined),
      deleteService: vi.fn().mockResolvedValue(undefined),
      saveHours: vi.fn().mockResolvedValue(undefined),
      setSlotStep: vi.fn().mockResolvedValue(undefined),
    };
    publicHours.load.mockClear();
    TestBed.configureTestingModule({
      providers: [
        provideRouter([]),
        { provide: SettingsApi, useValue: api },
        { provide: BusinessHoursService, useValue: publicHours },
      ],
    });
  });

  async function create() {
    const fixture = TestBed.createComponent(SettingsPage);
    await fixture.whenStable();
    await vi.waitFor(() => expect(fixture.componentInstance.state()).not.toBe('loading'));
    await fixture.whenStable();
    return { fixture, page: fixture.componentInstance, el: fixture.nativeElement as HTMLElement };
  }

  it('loads services, weekly hours (Monday first) and the slot step', async () => {
    const { page, el } = await create();
    expect(el.textContent).toContain('Corte');
    expect(page.days().map((d) => d.label)[0]).toBe('Lunes');
    expect(page.days().find((d) => d.weekday === 1)).toMatchObject({
      open: true,
      opens: '09:00',
      closes: '18:00',
    });
    expect(page.days().find((d) => d.weekday === 0)?.open).toBe(false);
    expect(page.step()).toBe(30);
  });

  it('shows an error with retry when loading fails', async () => {
    api['listServices'].mockRejectedValueOnce(new Error('x'));
    const { fixture, page, el } = await create();
    expect(el.textContent).toContain('No pudimos cargar los ajustes');
    await page.load();
    await fixture.whenStable();
    expect(page.state()).toBe('ready');
  });

  it('creates a service with validated values and re-reads', async () => {
    const { page } = await create();
    page.newService();
    page.formName.set('  Color ');
    page.formDuration.set('60');
    page.formPrice.set('20000');
    api['listServices'].mockClear();
    await page.saveService();
    expect(api['saveService']).toHaveBeenCalledWith(null, {
      name: 'Color',
      duration_minutes: 60,
      price: 20000,
    });
    expect(api['listServices']).toHaveBeenCalledTimes(1);
    expect(page.editing()).toBeNull();
  });

  it('edits an existing service', async () => {
    const { page } = await create();
    page.editService(svc);
    page.formPrice.set('9000');
    await page.saveService();
    expect(api['saveService']).toHaveBeenCalledWith(1, {
      name: 'Corte',
      duration_minutes: 30,
      price: 9000,
    });
  });

  it('rejects invalid input without calling the API, and keeps the form on a database error', async () => {
    const { page } = await create();
    page.newService();
    page.formName.set('   ');
    await page.saveService();
    expect(api['saveService']).not.toHaveBeenCalled();
    expect(page.servicesMessage()).toContain('Revisá los datos');
    page.formName.set('X');
    page.formDuration.set('2.5');
    await page.saveService();
    expect(api['saveService']).not.toHaveBeenCalled();
    page.formDuration.set('3');
    api['saveService'].mockRejectedValueOnce(new SettingsWriteError('INVALID'));
    await page.saveService();
    expect(page.editing()).toBe(0);
    expect(page.servicesMessage()).toContain('Revisá los datos');
  });

  it('toggles active and explains why a used service cannot be deleted', async () => {
    const { page } = await create();
    await page.toggleActive(svc);
    expect(api['setServiceActive']).toHaveBeenCalledWith(1, false);
    api['deleteService'].mockRejectedValueOnce(new SettingsWriteError('IN_USE'));
    page.askDelete(1);
    await page.confirmDelete();
    expect(page.servicesMessage()).toContain('ya tiene turnos');
  });

  it('saves only open days and validates closing after opening', async () => {
    const { page } = await create();
    page.updateDay(2, { open: true, opens: '10:00', closes: '09:00' });
    await page.saveHours();
    expect(api['saveHours']).not.toHaveBeenCalled();
    expect(page.hoursMessage()).toContain('Martes');
    page.updateDay(2, { closes: '12:00' });
    await page.saveHours();
    expect(api['saveHours']).toHaveBeenCalledWith([
      { weekday: 1, opens_at: '09:00', closes_at: '18:00' },
      { weekday: 2, opens_at: '10:00', closes_at: '12:00' },
    ]);
    // R4: the public hours text is refreshed after a save.
    expect(publicHours.load).toHaveBeenCalledWith(true);
  });

  it('lists active future appointments that fall outside the hours, and keeps them', async () => {
    // 2030-01-08 is a Tuesday (closed in the fixture).
    future = [
      {
        id: 5,
        service_name: 'Corte',
        customer_name: 'Ana',
        starts_at: '2030-01-08T12:00:00Z',
        ends_at: '2030-01-08T12:30:00Z',
      },
    ];
    const { page, el } = await create();
    expect(page.outside().map((a) => a.id)).toEqual([5]);
    expect(el.textContent).toContain('Turnos fuera del horario actual');
  });

  it('changes the slot step only to 15 or 30', async () => {
    const { page } = await create();
    await page.saveStep('15');
    expect(api['setSlotStep']).toHaveBeenCalledWith(15);
    api['setSlotStep'].mockClear();
    await page.saveStep('20');
    expect(api['setSlotStep']).not.toHaveBeenCalled();
  });

  it('ignores a second write while one is in flight', async () => {
    let finish!: () => void;
    api['setServiceActive'].mockReturnValue(new Promise<void>((r) => (finish = r)));
    const { page } = await create();
    const first = page.toggleActive(svc);
    const second = page.toggleActive(svc);
    finish();
    await Promise.all([first, second]);
    expect(api['setServiceActive']).toHaveBeenCalledTimes(1);
  });
});
