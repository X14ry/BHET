import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import Login from './Login.jsx';

const reply = (status, json) =>
  Promise.resolve({ status, ok: status < 300, json: () => Promise.resolve(json) });

beforeEach(() => {
  globalThis.fetch = vi.fn();
});

describe('Login', () => {
  it('signs a moderator in', async () => {
    fetch.mockReturnValueOnce(
      reply(200, {
        data: { accessToken: 'a', refreshToken: 'r', user: { role: 'ADMIN', email: 'mod@bhet.local' } },
      }),
    );
    const onSignedIn = vi.fn();
    render(<Login onSignedIn={onSignedIn} />);
    await userEvent.type(screen.getByLabelText('Email'), '  mod@bhet.local ');
    await userEvent.type(screen.getByLabelText('Password'), 'secret');
    await userEvent.click(screen.getByRole('button', { name: 'Sign in' }));

    expect(onSignedIn).toHaveBeenCalledWith({ accessToken: 'a', refreshToken: 'r', email: 'mod@bhet.local' });
    // The email is trimmed before it is sent.
    expect(JSON.parse(fetch.mock.calls[0][1].body).email).toBe('mod@bhet.local');
  });

  it('shows why sign-in failed and keeps the form', async () => {
    fetch.mockReturnValueOnce(
      reply(401, { error: { code: 'INVALID_CREDENTIALS', message: 'Email or password is wrong.' } }),
    );
    const onSignedIn = vi.fn();
    render(<Login onSignedIn={onSignedIn} />);
    await userEvent.type(screen.getByLabelText('Email'), 'mod@bhet.local');
    await userEvent.type(screen.getByLabelText('Password'), 'nope');
    await userEvent.click(screen.getByRole('button', { name: 'Sign in' }));

    expect(await screen.findByRole('alert')).toHaveTextContent('Email or password is wrong.');
    expect(onSignedIn).not.toHaveBeenCalled();
    expect(screen.getByRole('button', { name: 'Sign in' })).toBeEnabled();
  });

  it('shows a notice passed in (for example, a session that ended)', () => {
    render(<Login notice="Your session ended. Please sign in again." onSignedIn={() => {}} />);
    expect(screen.getByRole('alert')).toHaveTextContent('Your session ended');
  });
});
