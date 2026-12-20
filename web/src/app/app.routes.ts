import { Routes } from '@angular/router';
import { AdminPage } from './admin/admin-page';
import { OwnerBookingPage } from './admin/owner-booking-page';
import { SettingsPage } from './admin/settings-page';
import { LoginPage } from './auth/login-page';
import { BookingPage } from './booking/booking-page';
import { ownerGuard } from './core/owner.guard';

export const routes: Routes = [
  { path: '', component: BookingPage, title: 'Turnera Pro · Reservá tu turno' },
  { path: 'login', component: LoginPage, title: 'Turnera Pro · Acceso' },
  { path: 'admin', component: AdminPage, canActivate: [ownerGuard], title: 'Turnera Pro · Panel' },
  {
    path: 'admin/ajustes',
    component: SettingsPage,
    canActivate: [ownerGuard],
    title: 'Turnera Pro · Ajustes',
  },
  {
    path: 'admin/reservar',
    component: OwnerBookingPage,
    canActivate: [ownerGuard],
    title: 'Turnera Pro · Reservar por teléfono',
  },
  { path: '**', redirectTo: '' },
];
