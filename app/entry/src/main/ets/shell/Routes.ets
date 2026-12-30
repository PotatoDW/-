export enum Page {
  Home = 'home',
  Devices = 'devices',
  Tickets = 'tickets',
  Inbox = 'inbox',
  Profile = 'profile'
}

export function resident(role: string): boolean {
  return role === 'STUDENT' || role === 'LEADER';
}

// A server role controls visibility, never authorization. Unknown roles get no business entries.
export function routes(role: string, dormId: string | null): Page[] {
  const result = [Page.Home];
  if (resident(role) && dormId) {
    result.push(Page.Devices, Page.Tickets);
  } else if (role === 'TECHNICIAN' || role === 'MANAGER') {
    result.push(Page.Tickets);
  }
  if (resident(role) || role === 'TECHNICIAN' || role === 'MANAGER' || role === 'ADMIN') {
    result.push(Page.Inbox);
  }
  result.push(Page.Profile);
  return result;
}

export function caption(page: Page, role: string): string {
  switch (page) {
    case Page.Home: return '首页';
    case Page.Devices: return '设备';
    case Page.Tickets: return role === 'MANAGER' ? '派单' : (role === 'TECHNICIAN' ? '工单' : '报修');
    case Page.Inbox: return '消息';
    case Page.Profile: return '我的';
  }
}

export function title(page: Page, role: string): string {
  switch (page) {
    case Page.Home: return resident(role) ? '我的宿舍' : '工作台';
    case Page.Devices: return '宿舍设备';
    case Page.Tickets: return role === 'MANAGER' ? '报修派单' : (role === 'TECHNICIAN' ? '我的工单' : '宿舍报修');
    case Page.Inbox: return '消息中心';
    case Page.Profile: return '个人中心';
  }
}

export function roomLabel(id: string | null): string {
  if (!id) {
    return '暂未绑定宿舍';
  }
  return /^d-[0-9]+$/.test(id) ? id.slice(2) + ' 室' : id;
}
