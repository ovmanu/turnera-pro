import { Routes } from '@angular/router';
import { BookingPage } from './booking/booking-page';

export const routes: Routes = [
  { path: '', component: BookingPage, title: 'Turnera Pro · Reservá tu turno' },
  { path: '**', redirectTo: '' },
];
