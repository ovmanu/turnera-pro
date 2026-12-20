import {
  ChangeDetectionStrategy,
  Component,
  computed,
  DestroyRef,
  effect,
  inject,
  input,
  OnInit,
  signal,
  viewChild,
  ElementRef,
} from '@angular/core';
import { ActivatedRoute, RouterLink } from '@angular/router';
import {
  addDays,
  BOOKING_HORIZON_DAYS,
  businessToday,
  formatBusinessDate,
  formatLongDate,
  formatPrice,
  formatTime,
} from '../core/business-time';
import { BookingDraftService } from '../core/booking-draft';
import { BookingApi, BookingError, Confirmation, Service } from './booking-api';

type LoadState = 'loading' | 'ready' | 'error';

const errorMessages: Record<string, string> = {
  SLOT_TAKEN: 'Ese horario se acaba de ocupar. Elegí otro de la lista actualizada.',
  PAST: 'Ese horario ya pasó. Elegí otro de la lista actualizada.',
  OUTSIDE_HOURS: 'Ese horario ya no está disponible. Elegí otro de la lista actualizada.',
  INVALID_SERVICE: 'Ese servicio ya no está disponible. Elegí otro.',
  INVALID_INPUT:
    'Revisá los datos: nombre de 1 a 100 caracteres, un teléfono de 8 a 15 dígitos y un email válido.',
  SERVICE_CHANGED:
    'El precio o la duración de ese servicio cambió. Actualizamos la lista: elegí el servicio de nuevo.',
  UNKNOWN:
    'No pudimos confirmar si tu turno quedó reservado. Actualizamos los horarios: revisalos antes de intentar de nuevo.',
};

/**
 * Public booking page: service -> date -> free slot -> name and phone -> confirmation.
 * With `owner` set (B13, route behind the owner guard) the same flow lets the signed-in owner
 * book a phone appointment; the database rules and errors are exactly the same.
 */
@Component({
  selector: 'app-booking-page',
  imports: [RouterLink],
  templateUrl: './booking-page.html',
  styleUrl: './booking-page.css',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class BookingPage implements OnInit {
  private readonly api = inject(BookingApi);
  private readonly drafts = inject(BookingDraftService);
  private readonly route = inject(ActivatedRoute);

  /** True when the owner books on behalf of a customer (changes only the wording and links). */
  readonly owner = input(false);

  readonly minDate = businessToday();
  readonly maxDate = addDays(this.minDate, BOOKING_HORIZON_DAYS);

  readonly services = signal<Service[]>([]);
  readonly servicesState = signal<LoadState>('loading');
  readonly service = signal<Service | null>(null);
  readonly date = signal(this.minDate);
  readonly slots = signal<string[]>([]);
  readonly slotsState = signal<LoadState>('ready');
  readonly slot = signal<string | null>(null);
  readonly customerName = signal('');
  readonly customerPhone = signal('');
  readonly customerEmail = signal('');
  readonly submitting = signal(false);
  readonly message = signal<string | null>(null);
  readonly confirmation = signal<Confirmation | null>(null);

  readonly canSubmit = computed(
    () =>
      !!this.service() &&
      !!this.slot() &&
      this.customerName().trim().length > 0 &&
      this.customerPhone().trim().length > 0 &&
      (this.owner() ? true : this.customerEmail().trim().length > 0) &&
      !this.submitting(),
  );

  private readonly confirmTitle = viewChild<ElementRef<HTMLElement>>('confirmTitle');

  readonly stepLabels = ['Servicio', 'Día y horario', 'Tus datos'];
  /** Current step for the stepper: 1 service, 2 day and slot, 3 customer data. */
  readonly step = computed(() => (!this.service() ? 1 : !this.slot() ? 2 : 3));

  readonly formatTime = formatTime;
  readonly formatLongDate = formatLongDate;
  readonly formatBusinessDate = formatBusinessDate;
  readonly formatPrice = formatPrice;

  constructor() {
    // Feeds the top bar with what is being chosen; cleared on confirmation and on leaving.
    effect(() => {
      const service = this.service();
      this.drafts.set(
        service && !this.confirmation()
          ? { serviceName: service.name, date: this.date(), slot: this.slot() }
          : null,
      );
    });
    // R4: after confirming, keyboard focus moves to the confirmation heading (not to <body>).
    effect(() => this.confirmTitle()?.nativeElement.focus());
    inject(DestroyRef).onDestroy(() => {
      this.destroyed = true;
      this.drafts.set(null);
    });
  }

  // R4: set when the page is left, so a booking that has not started yet is never sent.
  private destroyed = false;

  // Guards against answers arriving out of order when the user changes service or date fast.
  private slotsRequest = 0;

  ngOnInit(): void {
    void this.loadServices();
  }

  async loadServices(): Promise<void> {
    this.servicesState.set('loading');
    try {
      this.services.set(await this.api.listServices());
      this.servicesState.set('ready');
      this.preselectFromLink();
    } catch {
      this.servicesState.set('error');
    }
  }

  /**
   * The landing links to /reservar?servicio=<id>: select that service once, if it is still in the
   * catalog. Only on the first load, so retries or later reloads never override the customer's pick.
   */
  private preselectFromLink(): void {
    if (this.service() || this.preselected) return;
    this.preselected = true;
    const id = Number(this.route.snapshot.queryParamMap.get('servicio'));
    const wanted = this.services().find((s) => s.id === id);
    if (wanted) this.selectService(wanted);
  }

  private preselected = false;

  selectService(service: Service): void {
    if (this.submitting()) return;
    this.service.set(service);
    this.message.set(null);
    void this.loadSlots();
  }

  changeDate(value: string, input?: HTMLInputElement): void {
    if (this.submitting()) return;
    if (!value) {
      // Cleared control: keep the previous date and show it again.
      if (input) input.value = this.date();
      return;
    }
    this.date.set(value);
    this.message.set(null);
    void this.loadSlots();
  }

  selectSlot(slot: string): void {
    if (this.submitting()) return;
    this.slot.set(slot);
    this.message.set(null);
  }

  async loadSlots(): Promise<void> {
    const service = this.service();
    if (!service) return;
    const request = ++this.slotsRequest;
    this.slot.set(null);
    this.slotsState.set('loading');
    try {
      const slots = await this.api.getSlots(service.id, this.date());
      if (request !== this.slotsRequest) return;
      this.slots.set(slots);
      this.slotsState.set('ready');
    } catch (error) {
      if (request !== this.slotsRequest) return;
      this.slots.set([]);
      this.slotsState.set('error');
      if (error instanceof BookingError && error.code === 'INVALID_SERVICE') {
        this.message.set(errorMessages['INVALID_SERVICE']);
        this.service.set(null);
        this.slot.set(null);
        void this.loadServices();
      }
    }
  }

  async submit(): Promise<void> {
    const service = this.service();
    const slot = this.slot();
    if (!service || !slot || !this.canSubmit()) return;
    this.submitting.set(true);
    this.message.set(null);
    try {
      const changed = await this.serviceChanged(service);
      if (this.destroyed) return;
      if (changed) {
        this.message.set(errorMessages['SERVICE_CHANGED']);
        this.service.set(null);
        this.slot.set(null);
        this.slots.set([]);
        return;
      }
      const confirmation = await this.api.book(
        service.id,
        slot,
        this.customerName(),
        this.customerPhone(),
        this.customerEmail(),
      );
      this.confirmation.set(confirmation);
    } catch (error) {
      const code = error instanceof BookingError ? error.code : 'UNKNOWN';
      this.message.set(errorMessages[code]);
      if (
        code === 'SLOT_TAKEN' ||
        code === 'PAST' ||
        code === 'OUTSIDE_HOURS' ||
        code === 'UNKNOWN'
      ) {
        await this.loadSlots();
      } else if (code === 'INVALID_SERVICE') {
        this.service.set(null);
        this.slot.set(null);
        this.slots.set([]);
        await this.loadServices();
      }
    } finally {
      this.submitting.set(false);
    }
  }

  /**
   * B14: the owner may change a price or duration while the customer is choosing. Before booking,
   * re-read the catalog; if the chosen service differs, refresh the list and ask for a new
   * selection. A failed refresh does not block the booking (the database has the last word and
   * applies its current values). A service that disappeared falls through to INVALID_SERVICE.
   */
  private async serviceChanged(chosen: Service): Promise<boolean> {
    let fresh: Service[];
    try {
      fresh = await this.api.listServices();
    } catch {
      return false;
    }
    const current = fresh.find((s) => s.id === chosen.id);
    if (!current) return false;
    if (current.duration_minutes === chosen.duration_minutes && current.price === chosen.price) {
      return false;
    }
    this.services.set(fresh);
    this.servicesState.set('ready');
    return true;
  }

  startOver(): void {
    this.confirmation.set(null);
    this.slot.set(null);
    this.customerName.set('');
    this.customerPhone.set('');
    this.customerEmail.set('');
    this.message.set(null);
    void this.loadSlots();
  }
}
