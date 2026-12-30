import { http } from '@kit.NetworkKit';
import { Events } from './Events';

interface Envelope<T> {
  code: string;
  message: string;
  data: T;
  traceId: string;
}

export class ApiError extends Error {
  status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

// One client per login session. Never persist the password or log auth headers.
export class Api {
  readonly events: Events = new Events();
  private deadline: number = 0;
  private expiryTimer: number = -1;
  private closed: boolean = false;
  private origin: string;
  private token: string = '';
  private expired: () => void;

  constructor(origin: string, expired: () => void) {
    this.origin = origin.replace(/\/+$/, '');
    this.expired = expired;
  }

  setToken(token: string, seconds: number): void {
    if (this.closed || !token || !Number.isFinite(seconds) || seconds <= 0) {
      throw new ApiError(401, '登录凭证无效，请重新登录');
    }
    clearTimeout(this.expiryTimer);
    this.token = token;
    this.deadline = Date.now() + seconds * 1000;
    this.expiryTimer = setTimeout(() => this.expire(), seconds * 1000);
  }

  resume(): void {
    if (this.closed || !this.token) {
      return;
    }
    if (Date.now() >= this.deadline) {
      this.expire();
      return;
    }
    this.events.connect(this.origin, this.token);
  }

  close(): void {
    this.closed = true;
    clearTimeout(this.expiryTimer);
    this.token = '';
    this.events.clear();
  }

  private expire(): void {
    if (!this.closed) {
      this.close();
      this.expired();
    }
  }

  async get<T>(path: string): Promise<T> {
    return this.request<T>(path, http.RequestMethod.GET);
  }

  async post<T>(path: string, payload: Object): Promise<T> {
    return this.request<T>(path, http.RequestMethod.POST, JSON.stringify(payload));
  }

  private async request<T>(path: string, method: http.RequestMethod, body?: string): Promise<T> {
    if (this.closed) {
      throw new ApiError(401, '登录已失效');
    }
    const request = http.createHttp();
    const headers: Record<string, string> = { 'Content-Type': 'application/json' };
    if (this.token) {
      headers['Authorization'] = 'Bearer ' + this.token;
    }
    try {
      const response = await request.request(this.origin + '/api/v1' + path, {
        method: method, header: headers, extraData: body, usingCache: false,
        connectTimeout: 5000, readTimeout: 10000, expectDataType: http.HttpDataType.STRING
      });
      if (this.closed) {
        throw new ApiError(401, '登录已失效');
      }
      if (response.responseCode === 401 && this.token) {
        this.expire();
        throw new ApiError(401, '登录已失效，请重新登录');
      }
      if (response.responseCode === 404) {
        throw new ApiError(404, '服务暂未开放，请稍后重试');
      }
      const result = JSON.parse(response.result as string) as Envelope<T>;
      if (response.responseCode < 200 || response.responseCode >= 300 || result.code !== 'OK') {
        throw new ApiError(response.responseCode, result.message || '服务暂不可用');
      }
      return result.data;
    } catch (err) {
      if (err instanceof ApiError) {
        throw err;
      }
      throw new ApiError(0, '无法获取有效响应，请检查服务地址和网络');
    } finally {
      request.destroy();
    }
  }
}
