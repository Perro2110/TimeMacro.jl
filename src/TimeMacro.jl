module TimeMacro

"""
    @generic_timeout preprocess, time_expr, postprocess, timeout_sec
Generic macro to run an expression with preprocessing and postprocessing steps, enforcing a timeout.
# Arguments
- `preprocess`: Expression to run before timing (e.g., setup)
- `time_expr`: String expression to time (e.g., the main computation)
- `postprocess`: Expression to run after timing (e.g., cleanup)
- `timeout_sec`: Timeout in seconds
# Returns
- `Tuple{Any, Bool}`: (result, timed_out) where result is the output of `time_expr` and timed_out is a boolean flag
# Description
This macro allows for flexible execution of any expression with defined preprocessing and postprocessing steps,
while enforcing a timeout. It captures any errors and indicates if a timeout occurred.
"""
macro generic_timeout(preprocess, time_expr, postprocess, timeout_sec)
    return quote
        local preprocess = $(esc(preprocess))
        local time_expr = $(esc(time_expr))
        local postprocess = $(esc(postprocess))
        local timeout = $(esc(timeout_sec))

        local result = nothing
        local timed_out = false

        try
            # preprocess step
            Metakwargs = preprocess()

            # replace in time_expr any occurrence of #θϵθ# with  Metakworgs[i] variable
            time_expr = foldl(
                (s, v) -> replace(s, "#θϵθ#" => v, count = 1),
                Metakwargs;
                init = string(time_expr),
            )

            # start the subprocess
            local proc = run(`julia -e $time_expr`, wait = false)
            # for debug only
            # local proc = run(pipeline(`julia -e $script_file`, stdout=stdout, stderr=stderr), wait=false)

            # create timeout timer
            local timer = Timer(timeout) do t
                if process_running(proc)
                    @warn "Process exceeded timeout of $timeout seconds, killing..."
                    kill(proc, Base.SIGTERM)
                    sleep(0.5)
                    process_running(proc) && kill(proc, Base.SIGKILL)
                end
            end

            # wait for process to complete
            wait(proc)
            close(timer)

            # postprocess step
            postprocess(Metakwargs)

        catch e
            @warn "Error in @generic_timeout: $e"
            timed_out = true
        end

        (result, timed_out)
    end
end

export @generic_timeout

end
