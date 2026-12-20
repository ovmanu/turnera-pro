import { Routes } from '@angular/router';
import { AdminPage } from './admin/admin-page';
import { OwnerBookingPage } from './admin/owner-booking-page';
import { SettingsPage } from './admin/settings-page';
import { LoginPage } from './auth/login-page';
import { BookingPage } from './booking/booking-page';
import { pageTitle } from './core/brand';
import { HomePage } from './home/home-page';
import { ownerGuard } from './core/owner.guard';

export const routes: Routes = [
  { path: '', component: HomePage, title: pageTitle('Inicio') },
  { path: 'reservar', component: BookingPage, title: pageTitle('Reservá tu turno') },
  { path: 'login', component: LoginPage, title: pageTitle('Acceso') },
  { path: 'admin', component: AdminPage, canActivate: [ownerGuard], title: pageTitle('Panel') },
  {
    path: 'admin/ajustes',
    component: SettingsPage,
    canActivate: [ownerGuard],
    title: pageTitle('Ajustes'),
  },
  {
    path: 'admin/reservar',
    component: OwnerBookingPage,
    canActivate: [ownerGuard],
    title: pageTitle('Reservar por teléfono'),
  },
  { path: '**', redirectTo: '' },
];
