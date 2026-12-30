package com.dormlink;

import com.dormlink.common.ApiResult;
import com.dormlink.common.DormAccess;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.bind.annotation.*;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties = "DORMLINK_DEMO_PASSWORD=unit-test-only")
@ActiveProfiles("sandbox")
@AutoConfigureMockMvc
@Import(BaselineTest.PermissionProbe.class)
class BaselineTest {
    @Autowired MockMvc mvc;
    @Autowired ObjectMapper json;

    // Expose access checks only in the test context, without implementing E/F endpoints.
    @RestController
    static class PermissionProbe {
        @Autowired DormAccess rooms;
        @GetMapping("/api/v1/probe/{kind}/{room}")
        ApiResult<Boolean> probe(@PathVariable String kind, @PathVariable String room) {
            if (kind.equals("resident")) rooms.requireResident(room);
            else rooms.requireManager(room);
            return ApiResult.ok(true);
        }
    }

    private String token(String username) throws Exception {
        var body = mvc.perform(post("/api/v1/auth/login").contentType(MediaType.APPLICATION_JSON)
                .content("""
                    {"username":"%s","password":"unit-test-only"}
                    """.formatted(username))).andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data.token").isString())
                .andExpect(jsonPath("$.traceId").isString())
                .andReturn().getResponse().getContentAsString();
        return "Bearer " + json.readTree(body).at("/data/token").asText();
    }

    @Test void loginAndIdentity() throws Exception {
        for (String name : new String[]{"stu403","lead403","manager","repair","admin","stu404"}) {
            mvc.perform(get("/api/v1/me").header("Authorization", token(name)))
                .andExpect(status().isOk()).andExpect(jsonPath("$.data.userId").exists())
                .andExpect(jsonPath("$.data.roles[0]").isString())
                .andExpect(jsonPath("$.data.passwordHash").doesNotExist());
        }
    }

    @Test void rejectsInvalidLogin() throws Exception {
        mvc.perform(post("/api/v1/auth/login").contentType(MediaType.APPLICATION_JSON).content("{}"))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("INVALID_REQUEST"));
        mvc.perform(post("/api/v1/auth/login").contentType(MediaType.APPLICATION_JSON)
                .content("{\"username\":\"stu403\",\"password\":\"wrong\"}"))
                .andExpect(status().isUnauthorized());
    }

    @Test void requiresBearer() throws Exception {
        mvc.perform(get("/api/v1/me")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/v1/me").header("Authorization", "Bearer expired"))
                .andExpect(status().isUnauthorized()).andExpect(jsonPath("$.code").value("UNAUTHORIZED"));
    }

    @Test void restrictsRoomAndBuilding() throws Exception {
        var manager = token("manager");
        var student = token("stu403");
        mvc.perform(get("/api/v1/probe/resident/d-403").header("Authorization", student)).andExpect(status().isOk());
        mvc.perform(get("/api/v1/probe/resident/d-403").header("Authorization", token("stu404")))
                .andExpect(status().isForbidden()).andExpect(jsonPath("$.code").value("FORBIDDEN"));
        mvc.perform(get("/api/v1/probe/manager/d-403").header("Authorization", student)).andExpect(status().isForbidden());
        mvc.perform(get("/api/v1/probe/manager/d-403").header("Authorization", manager)).andExpect(status().isOk());
        mvc.perform(get("/api/v1/probe/manager/d-404").header("Authorization", manager)).andExpect(status().isForbidden());
    }

    @Test void openApiIsAvailableInSandbox() throws Exception {
        mvc.perform(get("/doc.html")).andExpect(status().isOk());
        mvc.perform(get("/v3/api-docs/swagger-config")).andExpect(status().isOk());
        mvc.perform(get("/v3/api-docs")).andExpect(status().isOk()).andExpect(jsonPath("$.openapi").exists());
    }
}
