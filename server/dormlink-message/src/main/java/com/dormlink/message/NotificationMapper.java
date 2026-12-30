package com.dormlink.message;

import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;

import java.util.List;

@Mapper
interface NotificationMapper {
    @Insert("""
            INSERT INTO notification (id, event_id, recipient_id, resource_id, title, created_at)
            VALUES (#{notification.notificationId}, #{eventId}, #{recipientId},
                    #{notification.resourceId}, #{notification.title}, #{notification.createdAt})
            """)
    void insert(String eventId, String recipientId, Notification notification);

    @Select("""
            SELECT id AS notification_id, resource_id, title, created_at
            FROM notification WHERE recipient_id = #{recipientId}
            ORDER BY created_at DESC, id DESC
            """)
    List<Notification> forRecipient(String recipientId);
}
