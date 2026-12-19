import { ChangeDetectionStrategy, Component, effect, inject } from '@angular/core';
import { Router } from '@angular/router';
import { AuthService } from '../core/auth';

/** Admin shell. The agenda arrives in B9 and the settings in B10. */
@Component({
  selector: 'app-admin-page',
  template: `
    <section class="card">
      <h2>Panel del dueño</h2>
      <p class="muted">Sesión: {{ email() }}</p>
      <p>La agenda y los ajustes llegan en los próximos pasos.</p>
      <button type="button" (click)="auth.signOut()">Salir</button>
    </section>
  `,
  styles: `
    :host {
      display: block;
      max-width: 40rem;
      margin: 0 auto;
      padding: 0 1rem 2rem;
    }
    .card {
      border: 1px solid #ddd;
      border-radius: 0.75rem;
      padding: 1rem;
      margin: 1rem 0;
    }
    h2 {
      font-size: 1.1rem;
      margin: 0 0 0.75rem;
    }
    .muted {
      color: #666;
    }
    button {
      font: inherit;
      cursor: pointer;
      border: 1px solid #bbb;
      border-radius: 0.5rem;
      background: #fff;
      padding: 0.6rem 0.9rem;
      min-height: 2.75rem;
    }
  `,
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class AdminPage {
  protected readonly auth = inject(AuthService);
  private readonly router = inject(Router);

  constructor() {
    // Expired session, sign-out in another tab or revoked ownership: leave the admin area.
    effect(() => {
      const kind = this.auth.state().kind;
      if (kind !== 'owner' && kind !== 'initializing') void this.router.navigate(['/login']);
    });
  }

  email(): string {
    const s = this.auth.state();
    return 'email' in s ? s.email : '';
  }
}
