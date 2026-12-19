import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { provideRouter, Router } from '@angular/router';
import { vi } from 'vitest';
import { AuthService, AuthState } from '../core/auth';
import { LoginPage } from './login-page';

describe('LoginPage', () => {
  const state = signal<AuthState>({ kind: 'signed-out' });
  const auth = {
    state,
    signIn: vi.fn(),
    signOut: vi.fn(),
    refresh: vi.fn(),
  };

  beforeEach(() => {
    state.set({ kind: 'signed-out' });
    auth.signIn.mockReset();
    TestBed.configureTestingModule({
      providers: [provideRouter([]), { provide: AuthService, useValue: auth }],
    });
  });

  async function create() {
    const fixture = TestBed.createComponent(LoginPage);
    await fixture.whenStable();
    return { fixture, page: fixture.componentInstance, el: fixture.nativeElement as HTMLElement };
  }

  it('shows the form when signed out and the error message on failed sign-in', async () => {
    auth.signIn.mockResolvedValue('Email o contraseña incorrectos.');
    const { fixture, page, el } = await create();
    expect(el.querySelector('form')).not.toBeNull();
    page.email.set('o@x.com');
    page.password.set('secret');
    await page.submit();
    await fixture.whenStable();
    expect(auth.signIn).toHaveBeenCalledWith('o@x.com', 'secret');
    expect(el.querySelector('[role="alert"]')?.textContent).toContain('incorrectos');
  });

  it('does not call sign-in without email and password, nor twice at once', async () => {
    let finish!: (v: null) => void;
    auth.signIn.mockReturnValue(new Promise((r) => (finish = r)));
    const { page } = await create();
    await page.submit();
    expect(auth.signIn).not.toHaveBeenCalled();
    page.email.set('o@x.com');
    page.password.set('secret');
    const first = page.submit();
    const second = page.submit();
    finish(null);
    await Promise.all([first, second]);
    expect(auth.signIn).toHaveBeenCalledTimes(1);
  });

  it('explains a denied account and offers to sign out', async () => {
    state.set({ kind: 'not-owner', email: 's@x.com' });
    const { el } = await create();
    expect(el.textContent).toContain('no tiene permiso');
    expect(el.querySelector('form')).toBeNull();
  });

  it('offers a retry when the permission check failed', async () => {
    state.set({ kind: 'error', email: 'o@x.com' });
    const { el } = await create();
    expect(el.textContent).toContain('No pudimos comprobar tu permiso');
  });

  it('goes to /admin once the owner is confirmed', async () => {
    const navigate = vi.spyOn(TestBed.inject(Router), 'navigate').mockResolvedValue(true);
    state.set({ kind: 'owner', email: 'o@x.com' });
    await create();
    expect(navigate).toHaveBeenCalledWith(['/admin']);
  });
});
