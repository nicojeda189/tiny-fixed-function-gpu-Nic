`timescale 1ns / 1ps

package geometry_pkg;

    // Geometry uses signed 32-bit fixed point with 16 fractional bits.
    localparam int GEOMETRY_WIDTH = 32;
    localparam int GEOMETRY_FRAC_BITS = 16;
    typedef logic signed [GEOMETRY_WIDTH-1:0] geometry_scalar_t;
    /* verilator lint_off UNUSEDPARAM */
    localparam geometry_scalar_t GEOMETRY_ONE = geometry_scalar_t'(1) << GEOMETRY_FRAC_BITS;
    /* verilator lint_on UNUSEDPARAM */
    typedef logic [11:0] rgb444_t;  // the color we packaging yo

    // Homogeneous vector before perspective division.
    typedef struct packed {
        geometry_scalar_t x;
        geometry_scalar_t y;
        geometry_scalar_t z;
        geometry_scalar_t w;
        rgb444_t color;  // this now correctly adds color to it all for clipping my module to use
    } xyzw_vector_t;

    // Geometry-space triangle, before conversion to screen coordinates.
    typedef struct packed {
    xyzw_vector_t vector_1;
    xyzw_vector_t vector_2;
    xyzw_vector_t vector_3;
} geometry_triangle_t;
    
    typedef geometry_scalar_t [3:0][3:0] transformation_matrix_t;

    function automatic transformation_matrix_t do_proj();
        transformation_matrix_t p = '0;
        p[0][0] = 32'sh0000_C000;
        p[1][1] = 32'sh0001_0000;
        p[2][2] = 32'shFFFE_FD6A;
        p[2][3] = 32'shFFFE_FD6A;
        p[3][2] = 32'shFFFF_0000;
        return p;
    endfunction

    /* verilator lint_off UNUSEDPARAM */
    localparam transformation_matrix_t PROJ_MATRIX = do_proj();
    /* verilator lint_on UNUSEDPARAM */

endpackage
