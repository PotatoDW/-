package com.dormlink.service;

import com.dormlink.common.ApiResult;
import com.fasterxml.jackson.core.JsonParser;
import com.fasterxml.jackson.core.JsonToken;
import com.fasterxml.jackson.databind.DeserializationContext;
import com.fasterxml.jackson.databind.JsonDeserializer;
import com.fasterxml.jackson.databind.annotation.JsonDeserialize;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import java.io.IOException;
import java.util.List;

@RestController
@RequestMapping("/api/v1/tickets")
public class TicketController {
    private final TicketService tickets;

    public TicketController(TicketService tickets) {
        this.tickets = tickets;
    }

    public record Create(@JsonDeserialize(using = Text.class) @NotBlank @Size(max = 48) String dormId,
                         @JsonDeserialize(using = Text.class) @NotBlank @Size(max = 120) String title,
                         @JsonDeserialize(using = Text.class) @NotBlank @Size(max = 2000) String description) {}

    public record Change(@NotNull Ticket.Action action,
                         @JsonDeserialize(using = Text.class) @Size(max = 48) String assigneeId,
                         @JsonDeserialize(using = Text.class) @Size(max = 500) String note) {}

    // Reject numbers and booleans instead of silently converting them to IDs or text.
    static class Text extends JsonDeserializer<String> {
        @Override
        public String deserialize(JsonParser parser, DeserializationContext context) throws IOException {
            if (!parser.hasToken(JsonToken.VALUE_STRING)) {
                return context.reportInputMismatch(String.class, "Expected a JSON string");
            }
            return parser.getText();
        }
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public ApiResult<TicketView> createTicket(@Valid @RequestBody Create request) {
        return ApiResult.ok(tickets.create(request));
    }

    @GetMapping
    public ApiResult<List<TicketView>> listTickets() {
        return ApiResult.ok(tickets.list());
    }

    @PostMapping("/{ticketId}/actions")
    public ApiResult<TicketView> advanceTicket(@PathVariable String ticketId, @Valid @RequestBody Change request) {
        return ApiResult.ok(tickets.advance(ticketId, request));
    }
}
