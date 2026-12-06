# Execute: vivado -mode batch -source run_xsim.tcl
set here [file dirname [file normalize [info script]]]
cd $here
file mkdir build_xsim
cd build_xsim
exec xvlog ../rtl/axi_lite_regs_accel.v ../rtl/axis_add.v ../tb/tb_soc_accel.v
exec xelab tb_soc_accel -s tb_sim
puts [exec xsim tb_sim -runall]
