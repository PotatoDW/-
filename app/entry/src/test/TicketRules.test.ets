import { describe, it, expect } from '@ohos/hypium';
import { Ticket, TicketEvent } from '../main/ets/service/TicketModels';
import {
  actionLabel,
  actionSuccessMessage,
  actionSummary,
  buildActionInput,
  canCreateTicket,
  canCreateTicketInDorm,
  DEFAULT_ASSIGNEE_ID,
  errorMessageForStatus,
  hasAction,
  isTicketRefreshEvent,
  RequestGuard,
  statusLabel,
  TicketEventGate,
  ticketInList,
  validateCreateTicket
} from '../main/ets/service/TicketRules';

function sampleTicket(): Ticket {
  return {
    ticketId: 'tk-01',
    dormId: 'd-403',
    title: '主灯闪烁',
    description: '403 宿舍主灯开启后持续闪烁',
    creatorId: 'u-01',
    assigneeId: null,
    status: 'OPEN',
    allowedActions: ['ASSIGN'],
    history: [{
      actorId: 'u-01',
      status: 'OPEN',
      occurredAt: '2026-12-30T14:10:00+08:00'
    }]
  };
}

function sampleEvent(eventId: string, type: string): TicketEvent {
  return {
    eventId: eventId,
    type: type,
    resourceId: 'tk-01',
    occurredAt: '2026-12-30T14:10:00+08:00'
  };
}

export default function ticketRulesTest() {
  describe('ticketRules', () => {
    it('mapsFiveTicketStatuses', 0, () => {
      expect(statusLabel('OPEN')).assertEqual('待处理');
      expect(statusLabel('ASSIGNED')).assertEqual('已派单');
      expect(statusLabel('IN_PROGRESS')).assertEqual('维修中');
      expect(statusLabel('RESOLVED')).assertEqual('待确认');
      expect(statusLabel('CLOSED')).assertEqual('已完成');
      expect(statusLabel('UNKNOWN')).assertEqual('未知状态');
    });

    it('onlyStudentsAndLeadersCanCreate', 0, () => {
      expect(canCreateTicket(['STUDENT'])).assertTrue();
      expect(canCreateTicket(['LEADER'])).assertTrue();
      expect(canCreateTicket(['MANAGER'])).assertFalse();
      expect(canCreateTicket(['TECHNICIAN'])).assertFalse();
      expect(canCreateTicket(['ADMIN'])).assertFalse();
      expect(canCreateTicket([])).assertFalse();
      expect(canCreateTicket(['MANAGER', 'LEADER'])).assertTrue();
      expect(canCreateTicketInDorm(['STUDENT'], 'd-403')).assertTrue();
      expect(canCreateTicketInDorm(['STUDENT'], null)).assertFalse();
      expect(canCreateTicketInDorm(['MANAGER'], 'd-403')).assertFalse();
    });

    it('validatesTheCreateFormBeforeCallingTheService', 0, () => {
      expect(validateCreateTicket(['STUDENT'], 'd-403', '主灯闪烁', '持续闪烁'))
        .assertEqual('');
      expect(validateCreateTicket(['MANAGER'], 'd-403', '主灯闪烁', '持续闪烁'))
        .assertEqual('当前身份不能创建报修单');
      expect(validateCreateTicket(['STUDENT'], null, '主灯闪烁', '持续闪烁'))
        .assertEqual('当前账号未绑定宿舍，无法创建报修单');
      expect(validateCreateTicket(['STUDENT'], 'd-403', '   ', '持续闪烁'))
        .assertEqual('请填写报修标题');
      expect(validateCreateTicket(['STUDENT'], 'd-403', '主灯闪烁', '  '))
        .assertEqual('请描述报修情况');
    });

    it('onlyOffersActionsFromAllowedActions', 0, () => {
      const ticket = sampleTicket();
      expect(hasAction(ticket, 'ASSIGN')).assertTrue();
      expect(hasAction(ticket, 'START')).assertFalse();
      ticket.allowedActions = ['START', 'COMPLETE'];
      expect(hasAction(ticket, 'ASSIGN')).assertFalse();
      expect(hasAction(ticket, 'START')).assertTrue();
      expect(hasAction(ticket, 'COMPLETE')).assertTrue();
    });

    it('onlyAssignCarriesTheAgreedTechnician', 0, () => {
      const assign = buildActionInput('ASSIGN', ' 请检查主灯 ');
      expect(assign.action).assertEqual('ASSIGN');
      expect(assign.assigneeId).assertEqual(DEFAULT_ASSIGNEE_ID);
      expect(assign.note).assertEqual('请检查主灯');
      const start = buildActionInput('START', '');
      expect(start.action).assertEqual('START');
      expect(start.assigneeId === undefined).assertTrue();
      expect(start.note === undefined).assertTrue();
      const complete = buildActionInput('COMPLETE', '已更换灯管');
      expect(complete.note).assertEqual('已更换灯管');
    });

    it('labelsAllActionsAndSummarizesServerActions', 0, () => {
      expect(actionLabel('ASSIGN')).assertEqual('派单');
      expect(actionLabel('START')).assertEqual('开始维修');
      expect(actionLabel('COMPLETE')).assertEqual('完工');
      expect(actionLabel('CONFIRM')).assertEqual('确认完成');
      expect(actionLabel('UNKNOWN')).assertEqual('操作');
      expect(actionSummary(['ASSIGN', 'START'])).assertEqual('派单 / 开始维修');
      expect(actionSummary([])).assertEqual('');
      expect(actionSuccessMessage('ASSIGN')).assertEqual('已派单给维修员');
      expect(actionSuccessMessage('COMPLETE')).assertEqual('已提交完工，等待报修人确认');
    });

    it('mapsApiStatusToActionableErrors', 0, () => {
      expect(errorMessageForStatus(401, '')).assertEqual('登录已失效，请重新登录');
      expect(errorMessageForStatus(403, '')).assertEqual('当前身份无权执行该操作');
      expect(errorMessageForStatus(409, '')).assertEqual('工单状态已发生变化，已重新查询，请确认最新状态');
      expect(errorMessageForStatus(503, '')).assertEqual('服务暂不可用，请稍后重试');
      expect(errorMessageForStatus(400, '标题过长')).assertEqual('标题过长');
      expect(errorMessageForStatus(0, '')).assertContain('网络');
    });

    it('findsTheSelectedTicketInTheLatestList', 0, () => {
      const tickets: Ticket[] = [sampleTicket()];
      const found = ticketInList(tickets, 'tk-01');
      expect(found === null).assertFalse();
      if (found !== null) {
        expect(found.title).assertEqual('主灯闪烁');
      }
      expect(ticketInList(tickets, 'tk-404') === null).assertTrue();
    });

    it('refreshesOnlyForTicketOrNotificationEvents', 0, () => {
      expect(isTicketRefreshEvent('ticket.updated')).assertTrue();
      expect(isTicketRefreshEvent('notification.created')).assertTrue();
      expect(isTicketRefreshEvent('device.updated')).assertFalse();
      expect(isTicketRefreshEvent('command.updated')).assertFalse();
    });

    it('deduplicatesTicketEventsByEventId', 0, () => {
      const gate = new TicketEventGate();
      expect(gate.accept(sampleEvent('ev-1', 'ticket.updated'))).assertTrue();
      expect(gate.accept(sampleEvent('ev-1', 'notification.created'))).assertFalse();
      expect(gate.accept(sampleEvent('ev-2', 'notification.created'))).assertTrue();
      expect(gate.accept(sampleEvent('ev-3', 'device.updated'))).assertFalse();
      expect(gate.accept(sampleEvent('', 'ticket.updated'))).assertFalse();
      gate.reset();
      expect(gate.accept(sampleEvent('ev-1', 'ticket.updated'))).assertTrue();
    });

    it('ignoresResponsesFromAnOlderSessionOrRefresh', 0, () => {
      const guard = new RequestGuard();
      const first = guard.begin();
      const second = guard.begin();
      expect(guard.isCurrent(first)).assertFalse();
      expect(guard.isCurrent(second)).assertTrue();
      guard.invalidate();
      expect(guard.isCurrent(second)).assertFalse();
    });
  });
}
