export class FakeSocket {
  readyState = 0;
  readonly sent: string[] = [];
  closed: { code: number; reason: string } | null = null;
  private readonly listeners = new Map<string, Array<(event: unknown) => void>>();

  constructor(readonly url: string) {}

  addEventListener(type: string, listener: (event: unknown) => void): void {
    const list = this.listeners.get(type) ?? [];
    list.push(listener);
    this.listeners.set(type, list);
  }

  send(data: string): void {
    this.sent.push(data);
  }

  close(code = 1000, reason = ''): void {
    if (this.readyState === 3) return;
    this.readyState = 3;
    this.closed = { code, reason };
    this.dispatch('close', { code, reason });
  }

  open(): void {
    this.readyState = 1;
    this.dispatch('open', {});
  }

  message(payload: unknown): void {
    const data = typeof payload === 'string' ? payload : JSON.stringify(payload);
    this.dispatch('message', { data });
  }

  serverClose(code = 1006, reason = ''): void {
    this.readyState = 3;
    this.dispatch('close', { code, reason });
  }

  sentJson(): unknown[] {
    return this.sent.map((raw) => JSON.parse(raw) as unknown);
  }

  private dispatch(type: string, event: unknown): void {
    for (const listener of [...(this.listeners.get(type) ?? [])]) listener(event);
  }
}
