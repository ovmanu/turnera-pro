import { TestBed } from '@angular/core/testing';
import { ActivatedRoute, convertToParamMap, provideRouter } from '@angular/router';
import { vi } from 'vitest';
import { BookingApi, BookingError, Confirmation, Service } from './booking-api';
import { BookingPage } from './booking-page';
import { BookingDraftService } from '../core/booking-draft';

const haircut: Service = { id: 1, name: 'Corte', duration_minutes: 30, price: 8000 };
const color: Service = { id: 2, name: 'Color', duration_minutes: 60, price: 20000 };
// 12:00Z and 12:30Z are 09:00 and 09:30 in Buenos Aires (UTC-3).
const slotA = '2030-01-07T12:00:00Z';
const slotB = '2030-01-07T12:30:00Z';
const confirmation: Confirmation = {
  service_name: 'Corte',
  starts_at: slotA,
  ends_at: '2030-01-07T12:30:00Z',
};

function deferred<T>() {
  let resolve!: (value: T) => void;
  let reject!: (reason: unknown) => void;
  const promise = new Promise<T>((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { promise, resolve, reject };
}

describe('BookingPage', () => {
  let api: {
    listServices: ReturnType<typeof vi.fn>;
    getSlots: ReturnType<typeof vi.fn>;
    book: ReturnType<typeof vi.fn>;
  };

  beforeEach(() => {
    api = {
      listServices: vi.fn().mockResolvedValue([haircut, color]),
      getSlots: vi.fn().mockResolvedValue([slotA, slotB]),
      book: vi.fn().mockResolvedValue(confirmation),
    };
    TestBed.configureTestingModule({
      providers: [provideRouter([]), { provide: BookingApi, useValue: api }],
    });
  });

  async function create() {
    const fixture = TestBed.createComponent(BookingPage);
    await fixture.whenStable();
    return { fixture, page: fixture.componentInstance, el: fixture.nativeElement as HTMLElement };
  }

  async function chooseSlotAndFill(
    fixture: Awaited<ReturnType<typeof create>>['fixture'],
    page: BookingPage,
  ) {
    page.selectService(haircut);
    await fixture.whenStable();
    page.selectSlot(slotA);
    page.customerName.set('Ana');
    page.customerPhone.set('1155551234');
    page.customerEmail.set('ana@example.com');
    await fixture.whenStable();
  }

  it('shows the demo notice and loads the services', async () => {
    const { el } = await create();
    expect(el.querySelector('.demo-notice')?.textContent).toContain('Demo');
    const titles = Array.from(el.querySelectorAll('.option-title')).map((e) => e.textContent);
    expect(titles).toEqual(['Corte', 'Color']);
  });

  it('shows an empty state when there are no services', async () => {
    api.listServices.mockResolvedValue([]);
    const { el } = await create();
    expect(el.textContent).toContain('Todavía no hay servicios disponibles');
    expect(el.querySelectorAll('.option').length).toBe(0);
  });

  it('shows an error and recovers on retry', async () => {
    api.listServices.mockRejectedValueOnce(new BookingError('UNKNOWN'));
    const { fixture, page, el } = await create();
    expect(el.textContent).toContain('No pudimos cargar los servicios');
    await page.loadServices();
    await fixture.whenStable();
    expect(page.servicesState()).toBe('ready');
    expect(el.querySelectorAll('.option').length).toBe(2);
  });

  it('loads the free slots when a service is selected', async () => {
    const { fixture, page, el } = await create();
    (el.querySelectorAll('.option')[0] as HTMLButtonElement).click();
    await fixture.whenStable();
    expect(api.getSlots).toHaveBeenCalledWith(haircut.id, page.date());
    expect(Array.from(el.querySelectorAll('.slot')).map((e) => e.textContent?.trim())).toEqual([
      '09:00',
      '09:30',
    ]);
  });

  it('shows an empty-day message when there are no slots', async () => {
    api.getSlots.mockResolvedValue([]);
    const { fixture, page, el } = await create();
    page.selectService(haircut);
    await fixture.whenStable();
    expect(el.textContent).toContain('No hay horarios libres ese día');
  });

  it('shows a slots error and allows retry', async () => {
    api.getSlots.mockRejectedValueOnce(new BookingError('UNKNOWN'));
    const { fixture, page, el } = await create();
    page.selectService(haircut);
    await fixture.whenStable();
    expect(el.textContent).toContain('No pudimos cargar los horarios');
    await page.loadSlots();
    await fixture.whenStable();
    expect(page.slots()).toEqual([slotA, slotB]);
  });

  it('ignores a slots answer that arrives after a newer request', async () => {
    const first = deferred<string[]>();
    api.getSlots.mockReturnValueOnce(first.promise).mockResolvedValueOnce([slotB]);
    const { fixture, page } = await create();
    page.selectService(haircut);
    page.selectService(color);
    await fixture.whenStable();
    first.resolve([slotA]);
    await fixture.whenStable();
    expect(page.slots()).toEqual([slotB]);
  });

  it('books and shows the confirmation', async () => {
    const { fixture, page, el } = await create();
    await chooseSlotAndFill(fixture, page);
    await page.submit();
    await fixture.whenStable();
    expect(api.book).toHaveBeenCalledWith(
      haircut.id,
      slotA,
      'Ana',
      '1155551234',
      'ana@example.com',
    );
    expect(el.querySelector('.confirmation')?.textContent).toContain('¡Turno reservado!');
    expect(el.querySelector('.confirmation')?.textContent).toContain('09:00');
  });

  it('shows a message and reloads the slots when the slot was taken', async () => {
    api.book.mockRejectedValueOnce(new BookingError('SLOT_TAKEN'));
    const { fixture, page, el } = await create();
    await chooseSlotAndFill(fixture, page);
    api.getSlots.mockClear();
    api.getSlots.mockResolvedValue([slotB]);
    await page.submit();
    await fixture.whenStable();
    expect(el.querySelector('[role="alert"]')?.textContent).toContain('se acaba de ocupar');
    expect(api.getSlots).toHaveBeenCalledTimes(1);
    expect(page.slots()).toEqual([slotB]);
    expect(page.slot()).toBeNull();
    expect(page.confirmation()).toBeNull();
  });

  it('says the result is uncertain on an unexpected error and refreshes the slots', async () => {
    api.book.mockRejectedValueOnce(new Error('network'));
    const { fixture, page } = await create();
    await chooseSlotAndFill(fixture, page);
    api.getSlots.mockClear();
    await page.submit();
    expect(page.message()).toContain('No pudimos confirmar si tu turno quedó reservado');
    expect(api.getSlots).toHaveBeenCalledTimes(1);
    expect(page.submitting()).toBe(false);
    expect(page.confirmation()).toBeNull();
  });

  it('clears the slot and hides the form when the service is no longer valid', async () => {
    api.book.mockRejectedValueOnce(new BookingError('INVALID_SERVICE'));
    const { fixture, page, el } = await create();
    await chooseSlotAndFill(fixture, page);
    await page.submit();
    await fixture.whenStable();
    expect(page.service()).toBeNull();
    expect(page.slot()).toBeNull();
    expect(el.querySelector('form')).toBeNull();
    // initial load, the B14 pre-booking check, and the reload after INVALID_SERVICE
    expect(api.listServices).toHaveBeenCalledTimes(3);
  });

  it('ignores selection changes while a booking is in flight', async () => {
    const pending = deferred<Confirmation>();
    api.book.mockReturnValue(pending.promise);
    const { fixture, page, el } = await create();
    await chooseSlotAndFill(fixture, page);
    const inFlight = page.submit();
    await fixture.whenStable();
    api.getSlots.mockClear();
    page.selectService(color);
    page.selectSlot(slotB);
    page.changeDate('2030-01-08');
    expect(page.service()).toBe(haircut);
    expect(page.slot()).toBe(slotA);
    expect(api.getSlots).not.toHaveBeenCalled();
    expect(el.querySelector<HTMLButtonElement>('.option')?.disabled).toBe(true);
    pending.resolve(confirmation);
    await inFlight;
    expect(api.book).toHaveBeenCalledWith(
      haircut.id,
      slotA,
      'Ana',
      '1155551234',
      'ana@example.com',
    );
    expect(page.confirmation()).toEqual(confirmation);
  });

  it('keeps the previous date and restores the control when the date is cleared', async () => {
    const { fixture, page, el } = await create();
    page.selectService(haircut);
    await fixture.whenStable();
    const before = page.date();
    const input = el.querySelector<HTMLInputElement>('input[type="date"]')!;
    api.getSlots.mockClear();
    input.value = '';
    input.dispatchEvent(new Event('change'));
    await fixture.whenStable();
    expect(page.date()).toBe(before);
    expect(input.value).toBe(before);
    expect(api.getSlots).not.toHaveBeenCalled();
  });

  it('sends a single request on double submit', async () => {
    const pending = deferred<Confirmation>();
    api.book.mockReturnValue(pending.promise);
    const { fixture, page } = await create();
    await chooseSlotAndFill(fixture, page);
    const first = page.submit();
    const second = page.submit();
    expect(page.canSubmit()).toBe(false);
    pending.resolve(confirmation);
    await Promise.all([first, second]);
    expect(api.book).toHaveBeenCalledTimes(1);
  });

  it('does not call the API when submitting incomplete data', async () => {
    const { fixture, page } = await create();
    page.selectService(haircut);
    await fixture.whenStable();
    page.selectSlot(slotA);
    await page.submit();
    page.customerName.set('Ana');
    await page.submit();
    page.customerName.set('  ');
    page.customerPhone.set('1155551234');
    page.customerEmail.set('ana@example.com');
    await page.submit();
    expect(api.book).not.toHaveBeenCalled();
  });

  it('does not submit without name and phone', async () => {
    const { fixture, page } = await create();
    page.selectService(haircut);
    await fixture.whenStable();
    page.selectSlot(slotA);
    expect(page.canSubmit()).toBe(false);
    page.customerName.set('  ');
    page.customerPhone.set('1155551234');
    page.customerEmail.set('ana@example.com');
    expect(page.canSubmit()).toBe(false);
  });

  describe('service changed while choosing (B14)', () => {
    it('asks to choose again when the price or duration changed, and does not book', async () => {
      const { fixture, page, el } = await create();
      await chooseSlotAndFill(fixture, page);
      api.listServices.mockResolvedValue([{ ...haircut, price: 9500 }, color]);
      await page.submit();
      await fixture.whenStable();
      expect(api.book).not.toHaveBeenCalled();
      expect(page.service()).toBeNull();
      expect(page.slot()).toBeNull();
      expect(page.services()[0].price).toBe(9500);
      expect(el.querySelector('[role="alert"]')?.textContent).toContain('cambió');
      expect(page.customerName()).toBe('Ana');
      expect(page.submitting()).toBe(false);
    });

    it('books normally when the service is unchanged', async () => {
      const { fixture, page } = await create();
      await chooseSlotAndFill(fixture, page);
      await page.submit();
      expect(api.book).toHaveBeenCalledWith(1, slotA, 'Ana', '1155551234', 'ana@example.com');
      expect(page.confirmation()).not.toBeNull();
    });

    it('still books when the catalog refresh fails (the database has the last word)', async () => {
      const { fixture, page } = await create();
      await chooseSlotAndFill(fixture, page);
      api.listServices.mockRejectedValue(new BookingError('UNKNOWN'));
      await page.submit();
      expect(api.book).toHaveBeenCalled();
    });

    it('lets the database reject a service that disappeared', async () => {
      const { fixture, page } = await create();
      await chooseSlotAndFill(fixture, page);
      api.listServices.mockResolvedValue([color]);
      api.book.mockRejectedValue(new BookingError('INVALID_SERVICE'));
      await page.submit();
      await fixture.whenStable();
      expect(page.service()).toBeNull();
      expect(page.message()).toContain('ya no está disponible');
    });
  });

  it('has no owner links on the public page', async () => {
    const { el } = await create();
    expect(el.querySelector('.owner-bar')).toBeNull();
    expect(el.querySelector('a[href="/admin"]')).toBeNull();
  });

  describe('owner mode (B13)', () => {
    async function createOwner() {
      TestBed.configureTestingModule({ providers: [provideRouter([])] });
      const fixture = TestBed.createComponent(BookingPage);
      fixture.componentRef.setInput('owner', true);
      await fixture.whenStable();
      return {
        fixture,
        page: fixture.componentInstance,
        el: fixture.nativeElement as HTMLElement,
      };
    }

    it('shows the phone-booking header and a link back instead of the demo notice', async () => {
      const { el } = await createOwner();
      expect(el.querySelector('.demo-notice')).toBeNull();
      expect(el.querySelector('.owner-title')?.textContent).toContain('Reservar por teléfono');
      expect(el.querySelector('.owner-bar a')?.getAttribute('href')).toBe('/admin');
    });

    it('books through the same API and offers to go back to the agenda', async () => {
      const { fixture, page, el } = await createOwner();
      await chooseSlotAndFill(fixture, page);
      expect(el.querySelector('form h2')?.textContent).toContain('Datos del cliente');
      await page.submit();
      await fixture.whenStable();
      expect(api.book).toHaveBeenCalledWith(1, slotA, 'Ana', '1155551234', 'ana@example.com');
      expect(el.querySelector('.confirmation')?.textContent).toContain('Turno reservado');
      expect(el.querySelector('.confirmation a')?.getAttribute('href')).toBe('/admin');
    });

    it('shows the same database error messages', async () => {
      api.book.mockRejectedValue(new BookingError('SLOT_TAKEN'));
      const { fixture, page, el } = await createOwner();
      await chooseSlotAndFill(fixture, page);
      await page.submit();
      await fixture.whenStable();
      expect(el.querySelector('[role="alert"]')?.textContent).toContain('se acaba de ocupar');
    });
  });

  describe('B22 customer email', () => {
    it('requires an email for customers but not for the owner', async () => {
      const { fixture, page, el } = await create();
      page.selectService(haircut);
      await fixture.whenStable();
      page.selectSlot(slotA);
      page.customerName.set('Ana');
      page.customerPhone.set('1155551234');
      await fixture.whenStable();
      expect(page.canSubmit()).toBe(false);
      expect(el.querySelector<HTMLInputElement>('input[name="email"]')?.required).toBe(true);
      page.customerEmail.set('ana@example.com');
      expect(page.canSubmit()).toBe(true);
    });

    it('sends the email to the API', async () => {
      const { fixture, page } = await create();
      await chooseSlotAndFill(fixture, page);
      await page.submit();
      expect(api.book).toHaveBeenCalledWith(
        haircut.id,
        slotA,
        'Ana',
        '1155551234',
        'ana@example.com',
      );
    });
  });

  describe('B22 owner', () => {
    beforeEach(() => TestBed.configureTestingModule({ providers: [provideRouter([])] }));

    it('lets the owner book a phone customer without an email', async () => {
      const owner = TestBed.createComponent(BookingPage);
      owner.componentRef.setInput('owner', true);
      await owner.whenStable();
      const op = owner.componentInstance;
      op.selectService(haircut);
      await owner.whenStable();
      op.selectSlot(slotA);
      op.customerName.set('Phone');
      op.customerPhone.set('1155551234');
      expect(op.canSubmit()).toBe(true);
    });
  });

  describe('B27 preselect from the landing link', () => {
    async function createWithQuery(servicio: string | null) {
      TestBed.resetTestingModule();
      TestBed.configureTestingModule({
        providers: [
          { provide: BookingApi, useValue: api },
          {
            provide: ActivatedRoute,
            useValue: {
              snapshot: { queryParamMap: convertToParamMap(servicio ? { servicio } : {}) },
            },
          },
        ],
      });
      const fixture = TestBed.createComponent(BookingPage);
      await fixture.whenStable();
      return fixture.componentInstance;
    }

    it('selects the linked service and loads its slots', async () => {
      const page = await createWithQuery('2');
      expect(page.service()?.id).toBe(2);
      expect(api.getSlots).toHaveBeenCalledWith(2, page.date());
    });

    it('ignores an unknown or missing id', async () => {
      expect((await createWithQuery('999')).service()).toBeNull();
      expect((await createWithQuery('abc')).service()).toBeNull();
      expect((await createWithQuery(null)).service()).toBeNull();
    });
  });

  describe('R4', () => {
    it('does not send a booking if the page was left while the catalog was re-read', async () => {
      const { fixture, page } = await create();
      await chooseSlotAndFill(fixture, page);
      const reread = deferred<Service[]>();
      api.listServices.mockReturnValueOnce(reread.promise);
      const submitting = page.submit();
      fixture.destroy();
      reread.resolve([haircut, color]);
      await submitting;
      expect(api.book).not.toHaveBeenCalled();
    });

    it('moves keyboard focus to the confirmation heading', async () => {
      const { fixture, page, el } = await create();
      document.body.appendChild(el);
      await chooseSlotAndFill(fixture, page);
      await page.submit();
      await fixture.whenStable();
      expect(document.activeElement).toBe(el.querySelector('.confirmation h2'));
      el.remove();
    });
  });

  describe('B20 stepper, summary and draft', () => {
    it('advances the stepper and fills the summary panel as the customer chooses', async () => {
      const { fixture, page, el } = await create();
      expect(page.step()).toBe(1);
      expect(el.querySelector('.side')?.textContent).toContain('Elegí un servicio');
      page.selectService(haircut);
      await fixture.whenStable();
      expect(page.step()).toBe(2);
      page.selectSlot(slotA);
      await fixture.whenStable();
      expect(page.step()).toBe(3);
      const side = el.querySelector('.side')?.textContent ?? '';
      expect(side).toContain('Corte');
      expect(side).toContain('09:00');
      expect(el.querySelector('.step[aria-current="step"]')?.textContent).toContain('Tus datos');
    });

    it('feeds BookingDraftService while choosing and clears it after booking', async () => {
      const drafts = TestBed.inject(BookingDraftService);
      const { fixture, page } = await create();
      expect(drafts.draft()).toBeNull();
      page.selectService(haircut);
      await fixture.whenStable();
      expect(drafts.draft()).toEqual(expect.objectContaining({ serviceName: 'Corte', slot: null }));
      page.selectSlot(slotA);
      await fixture.whenStable();
      expect(drafts.draft()?.slot).toBe(slotA);
      page.customerName.set('Ana');
      page.customerPhone.set('1155551234');
      page.customerEmail.set('ana@example.com');
      await page.submit();
      await fixture.whenStable();
      expect(drafts.draft()).toBeNull();
    });
  });
});
