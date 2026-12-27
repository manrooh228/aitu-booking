import { describe, it, expect, vi, afterEach } from 'vitest'
import { login, logout } from './auth'

function mockLogin(role?: string) {
  const mock = vi.fn()
  mock.mockResolvedValueOnce(
    new Response(JSON.stringify({
      access_token: 'mock-token',
      token_type: 'bearer',
      user: {
        name: 'Test User',
        email: 'test@astanait.edu.kz',
        role
      }
    }), { status: 200 })
  )
  mock.mockResolvedValueOnce(
    new Response(null, { status: 204 })
  )
  vi.stubGlobal('fetch', mock)
  return mock
}

afterEach(() => {
  vi.unstubAllGlobals()
})

describe('Administrator authentication', () => {

  it('allows administrator login', async () => {
    mockLogin('admin')

    const session = await login(
      'test@astanait.edu.kz', 'test-password'
    )

    expect(session.user.role).toBe('admin')
  })

  it('denies student access', async () => {
    mockLogin('student')

    await expect(
      login('test@astanait.edu.kz', 'test-password')
    ).rejects.toThrow('Administrator access required')
  })

  it('denies access when role is missing', async () => {
    mockLogin()

    await expect(
      login('test@astanait.edu.kz', 'test-password')
    ).rejects.toThrow('Administrator access required')
  })

  it('rejects invalid credentials', async () => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(
      new Response(JSON.stringify({
        detail: 'Invalid credentials'
      }), { status: 401 })
    ))

    await expect(
      login('test@astanait.edu.kz', 'wrong-password')
    ).rejects.toThrow('Invalid credentials')
  })

  it('logs out successfully', async () => {
    const mock = vi.fn().mockResolvedValue(
      new Response(null, { status: 204 })
    )

    vi.stubGlobal('fetch', mock)

    await logout('mock-token')

    expect(mock).toHaveBeenCalledWith(
      expect.stringContaining('/auth/logout'),
      expect.objectContaining({
        method: 'POST',
        headers: { Authorization: 'Bearer mock-token' }
      })
    )
  })
})
