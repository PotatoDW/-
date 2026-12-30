package com.dormlink.system;

import cn.dev33.satoken.stp.StpUtil;
import com.dormlink.common.ApiResult;
import com.dormlink.common.Member;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1")
public class AccountController {
    private final Accounts accounts;

    public AccountController(Accounts accounts) {
        this.accounts = accounts;
    }

    public record Login(@NotBlank @Size(max = 64) String username,
                        @NotBlank @Size(max = 72) String password) {}
    public record Session(String token, long expiresInSeconds) {}

    @PostMapping("/auth/login")
    public ApiResult<Session> login(@Valid @RequestBody Login login) {
        accounts.authenticate(login.username(), login.password());
        return ApiResult.ok(new Session(StpUtil.getTokenValue(), StpUtil.getTokenTimeout()));
    }

    @GetMapping("/me")
    public ApiResult<Member> me() {
        return ApiResult.ok(accounts.current());
    }
}
