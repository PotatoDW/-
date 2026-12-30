package com.dormlink.service;

import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

@Mapper
interface TicketMapper {
    String TICKETS = """
            SELECT t.id AS ticket_id, t.dorm_id, t.title, t.description, t.creator_id, t.assignee_id,
                   t.status, t.updated_at, d.room_number, (m.user_id IS NOT NULL) AS managed
            FROM ticket t
            JOIN dorm d ON d.id = t.dorm_id
            LEFT JOIN building_manager m ON m.building_id = d.building_id AND m.user_id = #{userId}
            """;

    @Select(TICKETS + """
            WHERE (#{resident} = TRUE AND t.creator_id = #{userId})
               OR (#{technician} = TRUE AND t.assignee_id = #{userId})
               OR (#{manager} = TRUE AND m.user_id IS NOT NULL)
            ORDER BY t.created_at DESC, t.id DESC
            """)
    List<Ticket> visible(String userId, boolean resident, boolean technician, boolean manager);

    @Select(TICKETS + "WHERE t.id = #{ticketId}")
    Optional<Ticket> find(String ticketId, String userId);

    @Select("""
            <script>
            SELECT ticket_id, actor_id, status, occurred_at
            FROM ticket_history
            WHERE ticket_id IN
            <foreach collection="list" item="id" open="(" separator="," close=")">#{id}</foreach>
            ORDER BY occurred_at, id
            </script>
            """)
    List<TicketView.History> history(List<String> ticketIds);

    @Insert("""
            INSERT INTO ticket (id, dorm_id, title, description, creator_id, status, created_at, updated_at)
            VALUES (#{ticketId}, #{request.dormId}, #{request.title}, #{request.description},
                    #{creatorId}, 'OPEN', #{time}, #{time})
            """)
    void insert(String ticketId, TicketController.Create request, String creatorId, Instant time);

    @Update("""
            UPDATE ticket SET status = #{after}, assignee_id = #{assigneeId}, updated_at = #{time}
            WHERE id = #{ticketId} AND status = #{before}
            """)
    int advance(String ticketId, TicketStatus before, TicketStatus after, String assigneeId, Instant time);

    @Insert("""
            INSERT INTO ticket_history (id, ticket_id, actor_id, status, note, occurred_at)
            VALUES (#{eventId}, #{ticket.ticketId}, #{actorId}, #{ticket.status}, #{note}, #{ticket.updatedAt})
            """)
    void addHistory(String eventId, Ticket ticket, String actorId, String note);

    @Select("""
            SELECT u.id FROM app_user u
            JOIN user_role r ON r.user_id = u.id
            WHERE u.id = #{id} AND u.enabled = TRUE AND r.role_code = 'TECHNICIAN'
            """)
    Optional<String> technician(String id);

    @Select("""
            SELECT COUNT(*) > 0 FROM app_user u
            JOIN user_role r ON r.user_id = u.id
            WHERE u.id = #{id} AND u.enabled = TRUE AND r.role_code IN ('STUDENT', 'LEADER')
            """)
    boolean activeResident(String id);

    @Select("""
            SELECT u.id FROM dorm d
            JOIN building_manager m ON m.building_id = d.building_id
            JOIN app_user u ON u.id = m.user_id
            JOIN user_role r ON r.user_id = u.id
            WHERE d.id = #{dormId} AND u.enabled = TRUE AND r.role_code = 'MANAGER'
            """)
    List<String> managers(String dormId);
}
