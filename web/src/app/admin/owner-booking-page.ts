import { ChangeDetectionStrategy, Component } from '@angular/core';
import { BookingPage } from '../booking/booking-page';

/** B13: the public booking flow, behind the owner guard, for phone appointments. */
@Component({
  selector: 'app-owner-booking-page',
  imports: [BookingPage],
  template: '<app-booking-page [owner]="true" />',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class OwnerBookingPage {}
