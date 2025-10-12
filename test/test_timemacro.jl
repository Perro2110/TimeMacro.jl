using Test
using TimeMacro

@testset "TimeMacro.@generic_timeout Tests" begin

    # ===== Helper Functions for Testing =====

    # Preprocess that returns empty array
    function empty_preprocess()
        return String[]
    end

    # Preprocess that returns parameters to substitute
    function params_preprocess()
        return ["10", "20", "30"]
    end

    # Preprocess that prepares temporary files
    function file_preprocess()
        tmpfile = tempname()
        open(tmpfile, "w") do f
            write(f, "test data")
        end
        return [tmpfile]
    end

    # Empty postprocess
    function empty_postprocess(meta)
        nothing
    end

    # Postprocess that cleans up files
    function cleanup_postprocess(meta)
        for file in meta
            isfile(file) && rm(file)
        end
    end

    # Postprocess that verifies results
    global postprocess_called = false
    function verify_postprocess(meta)
        global postprocess_called = true
    end

    @testset "Basic functionality" begin
        @testset "Simple execution without parameters" begin
            result, timed_out = @generic_timeout(
                empty_preprocess,
                "println(\"Hello World\")",
                empty_postprocess,
                5.0
            )
            @test timed_out == false
            @test result === nothing  # The macro always returns nothing for result
        end

        @testset "Execution with timeout" begin
            result, timed_out =
                @generic_timeout(empty_preprocess, "sleep(10)", empty_postprocess, 1.0)
            @test timed_out == true
            @test result === nothing
        end

        @testset "Quick computation completes" begin
            result, timed_out = @generic_timeout(
                empty_preprocess,
                "x = 1 + 1; println(x)",
                empty_postprocess,
                2.0
            )
            @test timed_out == false
        end
    end

    @testset "Parameter substitution with #θϵθ#" begin
        @testset "Single parameter substitution" begin
            function single_param_preprocess()
                return ["42"]
            end

            result, timed_out = @generic_timeout(
                single_param_preprocess,
                "x = #θϵθ#; println(x * 2)",
                empty_postprocess,
                2.0
            )
            @test timed_out == false
        end

        @testset "Multiple parameters substitution" begin
            function multi_param_preprocess()
                return ["10", "20", "30"]
            end

            result, timed_out = @generic_timeout(
                multi_param_preprocess,
                "a = #θϵθ#; b = #θϵθ#; c = #θϵθ#; println(a + b + c)",
                empty_postprocess,
                2.0
            )
            @test timed_out == false
        end

        @testset "String parameter substitution" begin
            function string_param_preprocess()
                return ["\"Hello\"", "\"World\""]
            end

            result, timed_out = @generic_timeout(
                string_param_preprocess,
                "s1 = #θϵθ#; s2 = #θϵθ#; println(s1 * \" \" * s2)",
                empty_postprocess,
                2.0
            )
            @test timed_out == false
        end

        @testset "Complex expression substitution" begin
            function complex_param_preprocess()
                return ["[1,2,3]", "sum", "10"]
            end

            result, timed_out = @generic_timeout(
                complex_param_preprocess,
                "arr = #θϵθ#; op = #θϵθ#; val = #θϵθ#; println(op(arr) + val)",
                empty_postprocess,
                2.0
            )
            @test timed_out == false
        end
    end

    @testset "Preprocess and Postprocess integration" begin
        @testset "Postprocess is called after successful execution" begin
            global postprocess_called = false

            result, timed_out =
                @generic_timeout(empty_preprocess, "x = 1", verify_postprocess, 2.0)

            @test timed_out == false
            @test postprocess_called == true
        end

        @testset "File cleanup in postprocess" begin
            function create_temp_preprocess()
                tmpfile = tempname()
                open(tmpfile, "w") do f
                    write(f, "temporary data")
                end
                return [tmpfile]
            end

            function cleanup_files_postprocess(meta)
                for file in meta
                    isfile(file) && rm(file)
                end
            end

            result, timed_out = @generic_timeout(
                create_temp_preprocess,
                "println(\"Working with temp files\")",
                cleanup_files_postprocess,
                2.0
            )

            @test timed_out == false
        end

        @testset "Preprocess prepares data for time_expr" begin
            function data_preprocess()
                # Prepare data that will be used in time_expr
                return ["100", "sqrt"]
            end

            result, timed_out = @generic_timeout(
                data_preprocess,
                "val = #θϵθ#; op = #θϵθ#; println(op(val))",
                empty_postprocess,
                2.0
            )

            @test timed_out == false
        end
    end

    @testset "Error handling" begin
        @testset "Syntax error in time_expr" begin
            result, timed_out = @generic_timeout(
                empty_preprocess,
                "this is not valid julia code",
                empty_postprocess,
                2.0
            )
            # Should handle the error and report timeout
            @test timed_out == true
        end

        @testset "Runtime error in time_expr" begin
            result, timed_out = @generic_timeout(
                empty_preprocess,
                "x = 1/0",  # Division by zero
                empty_postprocess,
                2.0
            )
            @test timed_out == true  # Error is caught and reported as timeout
        end

        @testset "Error in preprocess" begin
            function failing_preprocess()
                error("Preprocess failed!")
            end

            result, timed_out = @generic_timeout(
                failing_preprocess,
                "println(\"test\")",
                empty_postprocess,
                2.0
            )
            @test timed_out == true
        end

        @testset "Error in postprocess" begin
            function failing_postprocess(meta)
                error("Postprocess failed!")
            end

            result, timed_out = @generic_timeout(
                empty_preprocess,
                "println(\"test\")",
                failing_postprocess,
                2.0
            )
            @test timed_out == true
        end
    end

    @testset "Timeout behavior" begin
        @testset "Very short timeout" begin
            result, timed_out = @generic_timeout(
                empty_preprocess,
                "sleep(0.1)",
                empty_postprocess,
                0.01  # 10ms timeout
            )
            @test timed_out == true
        end

        @testset "Zero timeout" begin
            result, timed_out =
                @generic_timeout(empty_preprocess, "x = 1", empty_postprocess, 0.0)
            @test timed_out == true
        end

        @testset "Large timeout for quick operation" begin
            result, timed_out =
                @generic_timeout(empty_preprocess, "x = 1 + 1", empty_postprocess, 100.0)
            @test timed_out == false
        end

        @testset "Process is killed on timeout" begin
            # Verify that the process is actually terminated
            start_time = time()
            result, timed_out = @generic_timeout(
                empty_preprocess,
                "while true; sleep(0.1); end",  # Infinite loop
                empty_postprocess,
                1.0
            )
            elapsed = time() - start_time

            @test timed_out == true
            @test elapsed < 2.0  # Should terminate within ~1.5 seconds
        end
    end

    @testset "Complex scenarios" begin
        @testset "Multi-line Julia code" begin
            julia_code = """
            function factorial(n)
                n <= 1 ? 1 : n * factorial(n-1)
            end
            result = factorial(5)
            println(result)
            """

            result, timed_out =
                @generic_timeout(empty_preprocess, julia_code, empty_postprocess, 3.0)
            @test timed_out == false
        end

        @testset "Code with package imports" begin
            # Test with code that uses standard packages
            code = """
            using Statistics
            data = [1, 2, 3, 4, 5]
            println(mean(data))
            """

            result, timed_out =
                @generic_timeout(empty_preprocess, code, empty_postprocess, 5.0)
            @test timed_out == false
        end

        @testset "Parameter substitution in complex code" begin
            function setup_preprocess()
                return ["10", "20", "[1,2,3,4,5]"]
            end

            complex_code = """
            a = #θϵθ#
            b = #θϵθ#
            data = #θϵθ#
            result = a + b + sum(data)
            println(result)
            """

            result, timed_out =
                @generic_timeout(setup_preprocess, complex_code, empty_postprocess, 3.0)
            @test timed_out == false
        end

        @testset "Nested substitutions" begin
            function nested_params()
                return ["Dict(:a => 1, :b => 2)", "[:a, :b]"]
            end

            code = """
            d = #θϵθ#
            keys_to_check = #θϵθ#
            for k in keys_to_check
                println(d[k])
            end
            """

            result, timed_out =
                @generic_timeout(nested_params, code, empty_postprocess, 2.0)
            @test timed_out == false
        end
    end

    @testset "Edge cases" begin
        @testset "Empty time_expr" begin
            result, timed_out =
                @generic_timeout(empty_preprocess, "", empty_postprocess, 1.0)
            # Empty code should complete successfully
            @test timed_out == false
        end

        @testset "No parameter placeholders" begin
            function unused_params()
                return ["unused1", "unused2"]
            end

            result, timed_out = @generic_timeout(
                unused_params,
                "println(\"No placeholders here\")",
                empty_postprocess,
                2.0
            )
            @test timed_out == false
        end

        @testset "More placeholders than parameters" begin
            function insufficient_params()
                return ["only_one"]
            end

            result, timed_out = @generic_timeout(
                insufficient_params,
                "a = #θϵθ#; b = #θϵθ#",  # Two placeholders, only one parameter
                empty_postprocess,
                2.0
            )
            # This should cause an error
            @test timed_out == true
        end

        @testset "Special characters in parameters" begin
            function special_chars_params()
                return ["\"Hello\\nWorld\"", "\"Tab\\there\""]
            end

            result, timed_out = @generic_timeout(
                special_chars_params,
                "s1 = #θϵθ#; s2 = #θϵθ#; println(s1); println(s2)",
                empty_postprocess,
                2.0
            )
            @test timed_out == false
        end
    end

    @testset "Performance scenarios" begin
        @testset "CPU intensive task with timeout" begin
            cpu_code = """
            function intensive_calc(n)
                sum = 0.0
                for i in 1:n
                    for j in 1:n
                        sum += sqrt(i*j)
                    end
                end
                return sum
            end
            intensive_calc(1000)
            """

            result, timed_out =
                @generic_timeout(empty_preprocess, cpu_code, empty_postprocess, 3.0)
            # Should complete within timeout
            @test timed_out == false
        end

        @testset "Memory intensive task" begin
            mem_code = """
            # Allocate a large but not excessive array
            data = zeros(1000, 1000)
            println(sum(data))
            """

            result, timed_out =
                @generic_timeout(empty_preprocess, mem_code, empty_postprocess, 5.0)
            @test timed_out == false
        end
    end
end
