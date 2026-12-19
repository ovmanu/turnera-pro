import { inject } from '@angular/core';
import { CanActivateFn, Router } from '@angular/router';
import { AuthService } from './auth';

/** Lets only a confirmed owner into /admin; everybody else goes to /login (which explains why). */
export const ownerGuard: CanActivateFn = async () => {
  const auth = inject(AuthService);
  const router = inject(Router);
  const state = await auth.whenReady();
  return state.kind === 'owner' ? true : router.createUrlTree(['/login']);
};
