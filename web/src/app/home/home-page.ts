import { ChangeDetectionStrategy, Component, inject, OnInit, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { BookingApi, Service } from '../booking/booking-api';
import { BRAND } from '../core/brand';
import { BusinessHoursService } from '../core/business-hours';
import { formatPrice } from '../core/business-time';

type LoadState = 'loading' | 'ready' | 'error';

/** Landing page: what the business offers and how to book. The booking flow lives at /reservar. */
@Component({
  selector: 'app-home-page',
  imports: [RouterLink],
  templateUrl: './home-page.html',
  styleUrl: './home-page.css',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class HomePage implements OnInit {
  private readonly api = inject(BookingApi);

  protected readonly brand = BRAND;
  protected readonly hours = inject(BusinessHoursService);
  protected readonly services = signal<Service[]>([]);
  protected readonly state = signal<LoadState>('loading');
  protected readonly formatPrice = formatPrice;

  ngOnInit(): void {
    void this.load();
    void this.hours.load();
  }

  protected async load(): Promise<void> {
    this.state.set('loading');
    try {
      this.services.set(await this.api.listServices());
      this.state.set('ready');
    } catch {
      this.state.set('error');
    }
  }
}
