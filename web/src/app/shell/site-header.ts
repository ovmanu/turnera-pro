import {
  ChangeDetectionStrategy,
  Component,
  computed,
  inject,
  OnInit,
  signal,
} from '@angular/core';
import { RouterLink, RouterLinkActive } from '@angular/router';
import { AuthService } from '../core/auth';
import { BookingDraftService } from '../core/booking-draft';
import { BRAND } from '../core/brand';
import { BusinessHoursService } from '../core/business-hours';
import { formatBusinessDate, formatTime } from '../core/business-time';

/** Top navigation, owner menu and the booking info bar (fixed notice, then a draft summary). */
@Component({
  selector: 'app-site-header',
  imports: [RouterLink, RouterLinkActive],
  templateUrl: './site-header.html',
  styleUrl: './site-header.css',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class SiteHeader implements OnInit {
  protected readonly brand = BRAND;
  protected readonly auth = inject(AuthService);
  protected readonly hours = inject(BusinessHoursService);
  private readonly drafts = inject(BookingDraftService);

  protected readonly menuOpen = signal(false);
  protected readonly isOwner = computed(() => this.auth.state().kind === 'owner');
  protected readonly summary = computed(() => {
    const d = this.drafts.draft();
    if (!d) return null;
    const when = d.slot
      ? `${formatBusinessDate(d.date)}, ${formatTime(d.slot)}`
      : formatBusinessDate(d.date);
    return `${d.serviceName} · ${when}`;
  });

  ngOnInit(): void {
    void this.hours.load();
  }

  protected toggleMenu(): void {
    this.menuOpen.update((open) => !open);
  }

  protected closeMenu(): void {
    this.menuOpen.set(false);
  }

  protected signOut(): void {
    this.closeMenu();
    void this.auth.signOut();
  }
}
