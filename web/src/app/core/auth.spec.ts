import { TestBed } from '@angular/core/testing';
import { Router } from '@angular/router';
import { vi } from 'vitest';
import { AuthService } from './auth';
import { ownerGuard } from './owner.guard';
import { SUPABASE } from './supabase';

type AuthCallback = (event: string) => void;

function deferred<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((res) => {
    resolve = res;
  });
  return { promise, resolve };
}

function setup(options: {
  session?: { user: { email: string } } | null;
  sessionError?: unknown;
  rpc?: { data: unknown; error: unknown };
  signIn?: { error: unknown };
  getSession?: () => Promise<{
    data: { session: { user: { email: string } } | null };
    error: unknown;
  }>;
}) {
  let callback: AuthCallback = () => undefined;
  const client = {
    auth: {
      onAuthStateChange: vi.fn((cb: AuthCallback) => {
        callback = cb;
      }),
      getSession: vi.fn(
        options.getSession ??
          (async () => ({
            data: { session: options.session ?? null },
            error: options.sessionError ?? null,
          })),
      ),
      signInWithPassword: vi.fn(async () => options.signIn ?? { error: null }),
      signOut: vi.fn(async () => ({ error: null })),
    },
    rpc: vi.fn(async () => options.rpc ?? { data: false, error: null }),
  };
  TestBed.configureTestingModule({ providers: [{ provide: SUPABASE, useValue: client }] });
  return { client, emit: (e: string) => callback(e), auth: TestBed.inject(AuthService) };
}

describe('AuthService', () => {
  it('is signed out without a session and does not ask the database', async () => {
    const { auth, client } = setup({ session: null });
    expect(await auth.whenReady()).toEqual({ kind: 'signed-out' });
    expect(client.rpc).not.toHaveBeenCalled();
  });

  it('confirms the owner', async () => {
    const { auth, client } = setup({
      session: { user: { email: 'o@x.com' } },
      rpc: { data: true, error: null },
    });
    expect(await auth.whenReady()).toEqual({ kind: 'owner', email: 'o@x.com' });
    expect(client.rpc).toHaveBeenCalledWith('am_i_owner');
  });

  it('denies a signed-in user who is not the owner', async () => {
    const { auth } = setup({
      session: { user: { email: 's@x.com' } },
      rpc: { data: false, error: null },
    });
    expect(await auth.whenReady()).toEqual({ kind: 'not-owner', email: 's@x.com' });
  });

  it('reports an error (not a denial) when the check fails', async () => {
    const { auth } = setup({
      session: { user: { email: 'o@x.com' } },
      rpc: { data: null, error: { message: 'boom' } },
    });
    expect(await auth.whenReady()).toEqual({ kind: 'error', email: 'o@x.com' });
  });

  it('reports an error when the session cannot be read', async () => {
    const { auth } = setup({ sessionError: new Error('storage') });
    expect((await auth.whenReady()).kind).toBe('error');
  });

  it('returns a Spanish message for wrong credentials and none on success', async () => {
    const bad = setup({ signIn: { error: { code: 'invalid_credentials', status: 400 } } });
    expect(await bad.auth.signIn('a@b.com', 'x')).toBe('Email o contraseña incorrectos.');
    TestBed.resetTestingModule();
    const ok = setup({ session: { user: { email: 'o@x.com' } }, rpc: { data: true, error: null } });
    expect(await ok.auth.signIn('o@x.com', 'x')).toBeNull();
    expect(ok.auth.state()).toEqual({ kind: 'owner', email: 'o@x.com' });
  });

  it('goes back to signed out after signOut', async () => {
    const { auth, client } = setup({ session: null });
    await auth.whenReady();
    await auth.signOut();
    expect(client.auth.signOut).toHaveBeenCalled();
    expect(auth.state()).toEqual({ kind: 'signed-out' });
  });

  it('does not report ready from a superseded check (reload on a deep link)', async () => {
    // On a cold load supabase-js can emit an auth event (token refresh) while the first check is
    // still running. The first check is then discarded; ready must wait for the newer one,
    // otherwise the guard sees "initializing" and bounces the owner to /login.
    const session = { user: { email: 'o@x.com' } };
    const first = deferred<{ data: { session: typeof session }; error: null }>();
    const second = deferred<{ data: { session: typeof session }; error: null }>();
    const queue = [first.promise, second.promise];
    const { auth, emit } = setup({
      rpc: { data: true, error: null },
      getSession: () => queue.shift()!,
    });
    let settled: unknown = null;
    void auth.whenReady().then((state) => (settled = state));
    emit('TOKEN_REFRESHED');
    await new Promise((resolve) => setTimeout(resolve));
    first.resolve({ data: { session }, error: null });
    await new Promise((resolve) => setTimeout(resolve));
    expect(settled).toBeNull();
    second.resolve({ data: { session }, error: null });
    await new Promise((resolve) => setTimeout(resolve));
    expect(settled).toEqual({ kind: 'owner', email: 'o@x.com' });
  });

  it('re-checks when the auth state changes (e.g. session expired elsewhere)', async () => {
    const { auth, client, emit } = setup({
      session: { user: { email: 'o@x.com' } },
      rpc: { data: true, error: null },
    });
    await auth.whenReady();
    client.auth.getSession.mockResolvedValue({ data: { session: null }, error: null });
    emit('SIGNED_OUT');
    await vi.waitFor(() => expect(auth.state().kind).toBe('signed-out'));
  });
});

describe('ownerGuard', () => {
  async function run() {
    return TestBed.runInInjectionContext(() => ownerGuard({} as never, {} as never));
  }

  it('lets the owner in', async () => {
    setup({ session: { user: { email: 'o@x.com' } }, rpc: { data: true, error: null } });
    expect(await run()).toBe(true);
  });

  it('waits for the check and sends everybody else to /login', async () => {
    for (const config of [
      { session: null },
      { session: { user: { email: 's@x.com' } }, rpc: { data: false, error: null } },
      { session: { user: { email: 's@x.com' } }, rpc: { data: null, error: { message: 'x' } } },
    ]) {
      TestBed.resetTestingModule();
      setup(config);
      const result = await run();
      expect(result).not.toBe(true);
      expect(TestBed.inject(Router).serializeUrl(result as never)).toBe('/login');
    }
  });
});
