const API_URL = import.meta.env.VITE_API_URL ?? '/api'

export interface User {
  name: string
  email: string
  role?: 'admin' | 'student' | 'teacher'
  group: string | null
  student_id: string | null
}

export interface AuthResponse {
  access_token: string
  token_type: string
  user: User
}

export async function login(
  email: string,
  password: string
): Promise<AuthResponse> {
  const response = await fetch(`${API_URL}/auth/login`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      email: email.trim().toLowerCase(),
      password,
    }),
  })

  const data = await response.json()

  if (!response.ok) {
    throw new Error(
      typeof data.detail === 'string'
        ? data.detail
        : 'Login failed'
    )
  }

  if (data.user?.role !== 'admin') {
    await logout(data.access_token).catch(() => {})
    throw new Error('Administrator access required')
  }

  return data
}

export async function logout(token: string): Promise<void> {
  const response = await fetch(`${API_URL}/auth/logout`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
    },
  })

  if (!response.ok) {
    throw new Error('Logout failed')
  }
}
