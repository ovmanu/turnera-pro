import { ChangeDetectionStrategy, Component, effect, inject, OnInit, signal } from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { AuthService } from '../core/auth';
import { businessToday, formatBusinessDate, formatTime } from '../core/business-time';
import { AgendaApi, AgendaItem, CancelError } from './agenda-api';

type LoadState = 'loading' | 'ready' | 'error';

const cancelMessages: Record<string, string> = {
  ALREADY_CANCELLED: 'Ese turno ya estaba cancelado.',
  PAST: 'Ese turno ya empezó o pasó: no se puede cancelar.',
  NOT_FOUND: 'No encontramos ese turno.',
  FORBIDDEN: 'Tu cuenta no tiene permiso para cancelar turnos.',
  UNKNOWN: 'No pudimos cancelar el turno. Revisá tu conexión e intentá de nuevo.',
};

/** Owner panel: day agenda with cancellation. Settings arrive in B10. */
@Component({
  selector: 'app-admin-page',
  imports: [RouterLink],
  templateUrl: './admin-page.html',
  styleUrl: './admin-page.css',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class AdminPage implements OnInit {
  protected readonly auth = inject(AuthService);
  private readonly api = inject(AgendaApi);
  private readonly router = inject(Router);

  readonly date = signal(businessToday());
  readonly items = signal<AgendaItem[]>([]);
  readonly state = signal<LoadState>('loading');
  /** Appointment waiting for the owner's confirmation to be cancelled. */
  readonly confirming = signal<number | null>(null);
  readonly cancelling = signal(false);
  readonly message = signal<string | null>(null);

  readonly formatTime = formatTime;
  readonly formatBusinessDate = formatBusinessDate;

  // Guards against answers arriving out of order when the date changes fast.
  private request = 0;

  constructor() {
    // Expired session, sign-out in another tab or revoked ownership: leave the admin area.
    effect(() => {
      const kind = this.auth.state().kind;
      if (kind !== 'owner' && kind !== 'initializing') void this.router.navigate(['/login']);
    });
  }

  ngOnInit(): void {
    void this.load();
  }

  email(): string {
    const s = this.auth.state();
    return 'email' in s ? s.email : '';
  }

  async load(): Promise<void> {
    const request = ++this.request;
    this.state.set('loading');
    this.confirming.set(null);
    try {
      const items = await this.api.listDay(this.date());
      if (request !== this.request) return;
      this.items.set(items);
      this.state.set('ready');
    } catch {
      if (request !== this.request) return;
      this.items.set([]);
      this.state.set('error');
    }
  }

  changeDate(value: string, input?: HTMLInputElement): void {
    if (this.cancelling()) return;
    if (!value) {
      if (input) input.value = this.date();
      return;
    }
    this.date.set(value);
    this.message.set(null);
    void this.load();
  }

  shiftDay(days: number): void {
    const [y, m, d] = this.date().split('-').map(Number);
    this.changeDate(new Date(Date.UTC(y, m - 1, d + days)).toISOString().slice(0, 10));
  }

  askCancel(id: number): void {
    if (this.cancelling()) return;
    this.message.set(null);
    this.confirming.set(id);
  }

  dismissCancel(): void {
    if (!this.cancelling()) this.confirming.set(null);
  }

  /** Cancellation is only offered for active appointments that have not started yet. */
  canCancel(item: AgendaItem): boolean {
    return item.status === 'active' && new Date(item.starts_at).getTime() > Date.now();
  }

  async confirmCancel(): Promise<void> {
    const id = this.confirming();
    if (id === null || this.cancelling()) return;
    this.cancelling.set(true);
    this.message.set(null);
    try {
      await this.api.cancel(id);
    } catch (error) {
      const code = error instanceof CancelError ? error.code : 'UNKNOWN';
      this.message.set(cancelMessages[code]);
    } finally {
      this.cancelling.set(false);
    }
    // Always re-read: the database is the source of truth, whatever the outcome was.
    await this.load();
  }
}
