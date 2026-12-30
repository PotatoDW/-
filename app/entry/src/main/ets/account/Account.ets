import { Api } from '../core/Api';

interface Credentials {
  username: string;
  password: string;
}

interface Session {
  token: string;
  expiresInSeconds: number;
}

export interface Member {
  userId: string;
  displayName: string;
  roles: string[];
  dormId: string | null;
}

export async function signIn(api: Api, username: string, password: string): Promise<Member> {
  const input: Credentials = { username: username, password: password };
  const session = await api.post<Session>('/auth/login', input);
  api.setToken(session.token, session.expiresInSeconds);
  return api.get<Member>('/me');
}

export function roleLabel(role: string): string {
  const names: Record<string, string> = {
    'STUDENT': '学生', 'LEADER': '宿舍长', 'MANAGER': '宿舍管理员',
    'TECHNICIAN': '维修人员', 'ADMIN': '系统管理员'
  };
  return names[role] || '成员';
}
