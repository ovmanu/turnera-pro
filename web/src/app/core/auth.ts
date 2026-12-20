import { inject, Injectable, signal } from '@angular/core';
import { SUPABASE } from './supabase';

/**
 * Where the visitor stands. The UI uses it for routing only: permissions are enforced by
 * the database (RLS and RPCs), never by this state.
 */
export type AuthState =
  | { kind: 'initializing' }
  | { kind: 'signed-out' }
  | { kind: 'owner'; email: string }
  | { kind: 'not-owner'; email: string }
  | { kind: 'error'; email: string };

/** Single source of truth for the session and the owner check (supabase-js keeps the session). */
@Injectable({ providedIn: 'root' })
export class AuthService {
  private readonly supabase = inject(SUPABASE);
  private readonly _state = signal<AuthState>({ kind: 'initializing' });
  readonly state = this._state.asReadonly();

  private resolveReady!: () => void;
  private readonly ready = new Promise<void>((resolve) => (this.resolveReady = resolve));
  // Guards against answers arriving out of order (sign-in, token refresh, sign-out).
  private checks = 0;

  constructor() {
    this.supabase.auth.onAuthStateChange((event) => {
      if (event === 'INITIAL_SESSION') return; // handled by the first refresh() below
      // Do not call supabase from inside this callback (it can deadlock): defer.
      setTimeout(() => void this.refresh());
    });
    void this.refresh();
  }

  /** Resolves with the state once the first check has finished. */
  async whenReady(): Promise<AuthState> {
    await this.ready;
    return this._state();
  }

  /** Reads the session and, if there is one, asks the database whether it is the owner. */
  async refresh(): Promise<void> {
    const check = ++this.checks;
    let next: AuthState;
    let email = '';
    try {
      const { data, error } = await this.supabase.auth.getSession();
      if (error) throw error;
      if (!data.session) {
        next = { kind: 'signed-out' };
      } else {
        email = data.session.user.email ?? '';
        const { data: isOwner, error: rpcError } = await this.supabase.rpc('am_i_owner');
        if (rpcError) throw rpcError;
        next = isOwner === true ? { kind: 'owner', email } : { kind: 'not-owner', email };
      }
    } catch {
      next = { kind: 'error', email };
    }
    // A superseded check must not release `whenReady`: the newer check will, with the right state.
    if (check !== this.checks) return;
    this._state.set(next);
    this.resolveReady();
  }

  /** Returns a user-facing Spanish message on failure, or null on success. */
  async signIn(email: string, password: string): Promise<string | null> {
    try {
      const { error } = await this.supabase.auth.signInWithPassword({ email, password });
      if (error) {
        return error.code === 'invalid_credentials' || error.status === 400
          ? 'Email o contraseña incorrectos.'
          : 'No pudimos iniciar sesión. Intentá de nuevo en un momento.';
      }
    } catch {
      return 'No pudimos iniciar sesión. Revisá tu conexión e intentá de nuevo.';
    }
    await this.refresh();
    return null;
  }

  async signOut(): Promise<void> {
    try {
      await this.supabase.auth.signOut();
    } finally {
      await this.refresh();
    }
  }
}
