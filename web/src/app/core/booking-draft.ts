import { Injectable, signal } from '@angular/core';

export interface BookingDraft {
  serviceName: string;
  date: string;
  slot: string | null;
}

/** What the customer is choosing right now; read by the top bar (B18). Display only. */
@Injectable({ providedIn: 'root' })
export class BookingDraftService {
  private readonly _draft = signal<BookingDraft | null>(null);
  readonly draft = this._draft.asReadonly();

  set(draft: BookingDraft | null): void {
    this._draft.set(draft);
  }
}
