import { InjectionToken } from '@angular/core';
import { createClient, SupabaseClient } from '@supabase/supabase-js';
import { supabaseConfig } from './supabase-config';

/** One Supabase client for the whole app (public key; access enforced by the database). */
export const SUPABASE = new InjectionToken<SupabaseClient>('SUPABASE', {
  providedIn: 'root',
  factory: () => createClient(supabaseConfig.url, supabaseConfig.publishableKey),
});
