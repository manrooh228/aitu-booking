import { useState } from 'react'
import type { FormEvent } from 'react'
import { login, logout } from './api/auth'
import type { AuthResponse } from './api/auth'

export default function App() {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const [loading, setLoading] = useState(false)
  const [session, setSession] = useState<AuthResponse | null>(null)

  async function handleLogin(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    setError('')
    setLoading(true)

    try {
      setSession(await login(email, password))
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Login failed')
    } finally {
      setLoading(false)
      setPassword('')
    }
  }

  async function handleLogout() {
    if (!session) return

    try {
      await logout(session.access_token)
    } catch {
      setError('Server logout failed. Please try again.')
    } finally {
      setSession(null)
    }
  }

  return (
    <main className="login-page">
      <section className="login-card">
        <div className="brand">AITU Booking</div>

        {session ? (
          <>
            <h1>Admin Panel</h1>
            <p>Welcome, {session.user.name}</p>
            <button onClick={handleLogout}>Sign out</button>
          </>
        ) : (
          <>
            <h1>Administrator login</h1>
            <p>Sign in with your university account.</p>

            <form onSubmit={handleLogin}>
              <label htmlFor="email">University email</label>
              <input
                id="email"
                type="email"
                placeholder="name@astanait.edu.kz"
                value={email}
                onChange={e => setEmail(e.target.value)}
                required
              />

              <label htmlFor="password">Password</label>
              <input
                id="password"
                type="password"
                placeholder="Enter your password"
                value={password}
                onChange={e => setPassword(e.target.value)}
                required
              />

              {error && <div className="error" role="alert">{error}</div>}

              <button disabled={loading}>
                {loading ? 'Signing in...' : 'Sign in'}
              </button>
            </form>
          </>
        )}
      </section>
    </main>
  )
}
