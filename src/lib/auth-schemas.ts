import { z } from "zod";

export const loginSchema = z.object({
  email: z.string().email("Format email tidak valid"),
  password: z.string().min(6, "Password minimal 6 karakter"),
});

export const signupSchema = z
  .object({
    displayName: z.string().min(2, "Nama minimal 2 karakter").or(z.literal("")).optional(),
    email: z.string().email("Format email tidak valid"),
    password: z.string().min(6, "Password minimal 6 karakter"),
    confirmPassword: z.string().min(6, "Password minimal 6 karakter"),
  })
  .refine((data) => data.password === data.confirmPassword, {
    message: "Password tidak cocok",
    path: ["confirmPassword"],
  });

export type LoginFormData = z.infer<typeof loginSchema>;
export type SignupFormData = z.infer<typeof signupSchema>;

const AUTH_ERRORS: Record<string, string> = {
  invalid_credentials: "Email atau password salah",
  email_not_confirmed: "Email belum dikonfirmasi. Cek inbox kamu dulu",
  user_already_exists: "Email sudah terdaftar",
  email_exists: "Email sudah terdaftar",
  email_address_invalid: "Format email tidak valid",
  weak_password: "Password terlalu lemah",
  same_password: "Password baru harus berbeda dari yang lama",
  over_request_rate_limit: "Terlalu banyak percobaan, coba lagi nanti",
  over_email_send_rate_limit: "Terlalu banyak email dikirim, coba lagi nanti",
};

export const authErrorMessage = (err: unknown, fallback: string): string =>
  AUTH_ERRORS[(err as { code?: string } | null)?.code ?? ""] ?? fallback;
