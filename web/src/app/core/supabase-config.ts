/**
 * Public Supabase settings for the browser. Both values are public by design: the
 * publishable key only grants what RLS, grants and the public RPC functions allow.
 * Never put the secret (service role) key here or anywhere in the frontend.
 */
export const supabaseConfig = {
  url: 'https://xrdiyndeealwqtcrcfzx.supabase.co',
  publishableKey: 'sb_publishable_JUTBiaQgn0bI8UhQhkiI1Q_ss9Amvcs',
} as const;
