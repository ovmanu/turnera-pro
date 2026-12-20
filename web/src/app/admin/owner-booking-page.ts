import { ChangeDetectionStrategy, Component, computed, effect, inject } from '@angular/core';
import { Router } from '@angular/router';
import { BookingPage } from '../booking/booking-page';
import { AuthService } from '../core/auth';

/**
 * B13: the public booking flow, behind the owner guard, for phone appointments.
 * R4: the guard only checks on entry, so this container stops rendering the form (destroying
 * the typed customer data) and goes to the login as soon as the owner session is gone.
 */
@Component({
  selector: 'app-owner-booking-page',
  imports: [BookingPage],
  template: '@if (isOwner()) { <app-booking-page [owner]="true" /> }',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class OwnerBookingPage {
  private readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  protected readonly isOwner = computed(() => this.auth.state().kind === 'owner');

  constructor() {
    effect(() => {
      if (this.auth.state().kind !== 'initializing' && !this.isOwner()) {
        void this.router.navigate(['/login']);
      }
    });
  }
}
