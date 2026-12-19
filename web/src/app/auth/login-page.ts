import { ChangeDetectionStrategy, Component, effect, inject, signal } from '@angular/core';
import { Router } from '@angular/router';
import { AuthService } from '../core/auth';

/** Owner login. Also explains denied and failed checks, since the guard sends everybody here. */
@Component({
  selector: 'app-login-page',
  templateUrl: './login-page.html',
  styleUrl: './login-page.css',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class LoginPage {
  protected readonly auth = inject(AuthService);
  private readonly router = inject(Router);

  readonly email = signal('');
  readonly password = signal('');
  readonly submitting = signal(false);
  readonly message = signal<string | null>(null);

  constructor() {
    effect(() => {
      if (this.auth.state().kind === 'owner') void this.router.navigate(['/admin']);
    });
  }

  async submit(): Promise<void> {
    if (this.submitting() || !this.email().trim() || !this.password()) return;
    this.submitting.set(true);
    this.message.set(null);
    try {
      this.message.set(await this.auth.signIn(this.email().trim(), this.password()));
    } finally {
      this.submitting.set(false);
    }
  }
}
