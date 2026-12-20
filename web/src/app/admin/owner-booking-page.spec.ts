import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';
import { provideRouter, Router } from '@angular/router';
import { vi } from 'vitest';
import { BookingApi } from '../booking/booking-api';
import { AuthService, AuthState } from '../core/auth';
import { OwnerBookingPage } from './owner-booking-page';

describe('OwnerBookingPage', () => {
  const state = signal<AuthState>({ kind: 'owner', email: 'o@example.com' });

  beforeEach(() => {
    state.set({ kind: 'owner', email: 'o@example.com' });
    TestBed.configureTestingModule({
      providers: [
        provideRouter([]),
        { provide: AuthService, useValue: { state } },
        { provide: BookingApi, useValue: { listServices: vi.fn().mockResolvedValue([]) } },
      ],
    });
  });

  it('removes the form (and the typed data) and goes to login when the session is lost', async () => {
    const navigate = vi.spyOn(TestBed.inject(Router), 'navigate').mockResolvedValue(true);
    const fixture = TestBed.createComponent(OwnerBookingPage);
    await fixture.whenStable();
    const el = fixture.nativeElement as HTMLElement;
    expect(el.querySelector('app-booking-page')).not.toBeNull();
    expect(navigate).not.toHaveBeenCalled();

    state.set({ kind: 'signed-out' });
    await fixture.whenStable();
    expect(el.querySelector('app-booking-page')).toBeNull();
    expect(el.querySelector('input')).toBeNull();
    expect(navigate).toHaveBeenCalledWith(['/login']);
  });
});
