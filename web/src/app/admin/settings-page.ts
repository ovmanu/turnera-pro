import { ChangeDetectionStrategy, Component, inject, OnInit, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { BusinessHoursService } from '../core/business-hours';
import { formatLongDate, formatPrice, formatTime, timeToMinutes } from '../core/business-time';
import { outsideHours } from './outside-hours';
import {
  FutureAppointment,
  HoursRow,
  ServiceRow,
  SettingsApi,
  SettingsWriteError,
} from './settings-api';

type LoadState = 'loading' | 'ready' | 'error';

export interface DayRow {
  weekday: number;
  label: string;
  open: boolean;
  opens: string;
  closes: string;
}

// Monday first, as people read a week; weekday numbers follow the database (0 = Sunday).
const WEEK: { weekday: number; label: string }[] = [
  { weekday: 1, label: 'Lunes' },
  { weekday: 2, label: 'Martes' },
  { weekday: 3, label: 'Miércoles' },
  { weekday: 4, label: 'Jueves' },
  { weekday: 5, label: 'Viernes' },
  { weekday: 6, label: 'Sábado' },
  { weekday: 0, label: 'Domingo' },
];

const writeMessages: Record<string, string> = {
  INVALID:
    'Revisá los datos: nombre de 1 a 100 caracteres, duración de 5 a 480 min y precio de 0 o más.',
  IN_USE:
    'Ese servicio ya tiene turnos y no se puede borrar. Desactivalo para que deje de ofrecerse.',
  UNKNOWN: 'No pudimos guardar el cambio. Revisá tu conexión e intentá de nuevo.',
};

/** Owner settings: services, weekly hours and slot step (B10). */
@Component({
  selector: 'app-settings-page',
  imports: [RouterLink],
  templateUrl: './settings-page.html',
  styleUrl: './settings-page.css',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class SettingsPage implements OnInit {
  private readonly api = inject(SettingsApi);
  private readonly publicHours = inject(BusinessHoursService);

  readonly state = signal<LoadState>('loading');
  readonly services = signal<ServiceRow[]>([]);
  readonly days = signal<DayRow[]>([]);
  readonly step = signal(30);
  readonly outside = signal<FutureAppointment[]>([]);
  private hours: HoursRow[] = [];

  /** null = form closed, 0 = new service, otherwise the id being edited. */
  readonly editing = signal<number | null>(null);
  readonly formName = signal('');
  readonly formDuration = signal('30');
  readonly formPrice = signal('0');
  readonly deleting = signal<number | null>(null);

  readonly busy = signal(false);
  readonly servicesMessage = signal<string | null>(null);
  readonly hoursMessage = signal<string | null>(null);
  readonly stepMessage = signal<string | null>(null);

  readonly formatPrice = formatPrice;
  readonly formatTime = formatTime;
  readonly formatLongDate = formatLongDate;

  ngOnInit(): void {
    void this.load();
  }

  async load(): Promise<void> {
    this.state.set('loading');
    try {
      const [services, hours, step, future] = await Promise.all([
        this.api.listServices(),
        this.api.listHours(),
        this.api.getSlotStep(),
        this.api.listFutureActive(),
      ]);
      this.services.set(services);
      this.setHours(hours);
      this.step.set(step);
      this.outside.set(outsideHours(future, hours));
      this.state.set('ready');
    } catch {
      this.state.set('error');
    }
  }

  private setHours(hours: HoursRow[]): void {
    this.hours = hours;
    this.days.set(
      WEEK.map((w) => {
        const h = hours.find((x) => x.weekday === w.weekday);
        return {
          weekday: w.weekday,
          label: w.label,
          open: !!h,
          opens: h ? h.opens_at.slice(0, 5) : '09:00',
          closes: h ? h.closes_at.slice(0, 5) : '18:00',
        };
      }),
    );
  }

  /** Runs a write; shows the reason on failure and always re-reads the database afterwards. */
  private async write(
    message: typeof this.servicesMessage,
    action: () => Promise<void>,
  ): Promise<boolean> {
    if (this.busy()) return false;
    this.busy.set(true);
    message.set(null);
    let ok = true;
    try {
      await action();
    } catch (error) {
      ok = false;
      message.set(writeMessages[error instanceof SettingsWriteError ? error.code : 'UNKNOWN']);
    } finally {
      this.busy.set(false);
    }
    await this.load();
    return ok;
  }

  // ---- services ----

  newService(): void {
    this.editing.set(0);
    this.formName.set('');
    this.formDuration.set('30');
    this.formPrice.set('0');
    this.servicesMessage.set(null);
  }

  editService(s: ServiceRow): void {
    this.editing.set(s.id);
    this.formName.set(s.name);
    this.formDuration.set(String(s.duration_minutes));
    this.formPrice.set(String(s.price));
    this.servicesMessage.set(null);
  }

  cancelEdit(): void {
    this.editing.set(null);
  }

  async saveService(): Promise<void> {
    const id = this.editing();
    if (id === null || this.busy()) return;
    const name = this.formName().trim();
    const duration = Number(this.formDuration());
    const price = Number(this.formPrice());
    if (!name || !Number.isInteger(duration) || !(price >= 0) || this.formPrice().trim() === '') {
      this.servicesMessage.set(writeMessages['INVALID']);
      return;
    }
    const ok = await this.write(this.servicesMessage, () =>
      this.api.saveService(id === 0 ? null : id, { name, duration_minutes: duration, price }),
    );
    if (ok) this.editing.set(null);
  }

  async toggleActive(s: ServiceRow): Promise<void> {
    await this.write(this.servicesMessage, () => this.api.setServiceActive(s.id, !s.active));
  }

  askDelete(id: number): void {
    this.deleting.set(id);
  }

  async confirmDelete(): Promise<void> {
    const id = this.deleting();
    if (id === null) return;
    this.deleting.set(null);
    await this.write(this.servicesMessage, () => this.api.deleteService(id));
  }

  // ---- weekly hours ----

  updateDay(weekday: number, patch: Partial<DayRow>): void {
    this.days.update((rows) => rows.map((r) => (r.weekday === weekday ? { ...r, ...patch } : r)));
  }

  async saveHours(): Promise<void> {
    const open = this.days().filter((d) => d.open);
    for (const d of open) {
      if (!d.opens || !d.closes || timeToMinutes(d.closes) <= timeToMinutes(d.opens)) {
        this.hoursMessage.set(`${d.label}: el cierre tiene que ser después de la apertura.`);
        return;
      }
    }
    await this.write(this.hoursMessage, () =>
      this.api.saveHours(
        open.map((d) => ({ weekday: d.weekday, opens_at: d.opens, closes_at: d.closes })),
      ),
    );
    // R4: refresh the public hours text shown by the header, landing and footer.
    void this.publicHours.load(true);
  }

  // ---- slot step ----

  async saveStep(value: string): Promise<void> {
    const minutes = Number(value);
    if (minutes !== 15 && minutes !== 30) return;
    await this.write(this.stepMessage, () => this.api.setSlotStep(minutes));
  }
}
