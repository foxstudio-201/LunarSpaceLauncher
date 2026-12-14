"""Build a GLFW 3.4 backend with an OSMesa framebuffer and UIKit presentation."""
from pathlib import Path
import subprocess
import shutil

REV = "7b6aead9fb88b3623e3b3725ebb42670cbe4c579"


def prepare(work):
    source=work/"glfw"
    if not source.is_dir():
        subprocess.run(["git","clone","--quiet","--depth","1","--branch","3.4",
                        "https://github.com/glfw/glfw.git",str(source)],check=True)
    if subprocess.check_output(["git","-C",str(source),"rev-parse","HEAD"],text=True).strip()!=REV:
        raise ValueError("Unexpected GLFW revision")
    subprocess.run(["git","-C",str(source),"diff","--exit-code","HEAD","--","src","include"],check=True)
    out=work/"glfw-ios"
    out.mkdir(exist_ok=True)
    def edit(unit, replacements):
        text=(source/"src"/unit).read_text(encoding="utf8")
        for before,after in replacements:
            if text.count(before)!=1:
                raise ValueError("Unexpected GLFW source in "+unit)
            text=text.replace(before,after)
        (out/unit).write_text("// Modified for UIKit by Xyo Launcher.\n"+text,encoding="utf8",newline="\n")
    edit("init.c",[(".platformID = GLFW_ANY_PLATFORM,", ".platformID = GLFW_PLATFORM_NULL,")])
    edit("osmesa_context.c", [
        ("if (OSMesaCreateContextAttribs)", "if (OSMesaCreateContextAttribs && !getenv(\"XYO_OSMESA_DEFAULT\"))"),
        ("if (ctxconfig->profile)","if (ctxconfig->profile && !getenv(\"XYO_OSMESA_DEFAULT\"))"),
        ("if (ctxconfig->forward)", "if (ctxconfig->forward && ctxconfig->profile != GLFW_OPENGL_CORE_PROFILE)"),
        ('"libOSMesa.8.dylib",','"@loader_path/libOSMesa.8.dylib",'),
        ("// No double buffering on OSMesa", '''
    extern void XyoPresentBuffer(void *,const void *,int,int,double);
    extern double CACurrentMediaTime(void);
    if (!window || !window->context.osmesa.buffer) return;
    void (*finish)(void)=(void (*)(void))OSMesaGetProcAddress("glFinish");
    double before=CACurrentMediaTime();
    if(finish)finish();
    XyoPresentBuffer(window, window->context.osmesa.buffer,
                     window->context.osmesa.width, window->context.osmesa.height,CACurrentMediaTime()-before);''')])
    edit("null_window.c",[
        ("void _glfwSetCursorModeNull(_GLFWwindow* window, int mode)\n{\n}", """
void _glfwSetCursorModeNull(_GLFWwindow* window, int mode){
    extern void XyoPointerLock(void *,int);
    XyoPointerLock(window,mode==GLFW_CURSOR_DISABLED);
}"""),
        ("void _glfwPollEventsNull(void)\n{\n}", """
extern void XyoReadInput(void);
void _glfwPollEventsNull(void){ XyoReadInput(); }
void XyoMovePointer(_GLFWwindow *window,double x,double y,int button,int down){
    if(window->cursorMode==GLFW_CURSOR_DISABLED){
        if(button<0)_glfwInputCursorPos(window,window->virtualCursorPosX+x,window->virtualCursorPosY+y);
        else _glfwInputMouseClick(window,button,down?GLFW_PRESS:GLFW_RELEASE,0);
        return;
    }
    _glfw.null.xcursor=window->null.xpos+x;
    _glfw.null.ycursor=window->null.ypos+y;
    _glfwInputCursorPos(window,x,y);
    if(button>=0)_glfwInputMouseClick(window,button,down?GLFW_PRESS:GLFW_RELEASE,0);
}
void XyoSendKey(_GLFWwindow *window,int key,int pressed,int mods){
    _glfwInputKey(window,key,key,pressed?GLFW_PRESS:GLFW_RELEASE,mods);
}
void XyoSendCharacter(_GLFWwindow *window,unsigned int codepoint,int mods){
    _glfwInputChar(window,codepoint,mods,GLFW_TRUE);
}"""),
        ("void _glfwWaitEventsNull(void)\n{\n}", "void _glfwWaitEventsNull(void){_glfwWaitEventsTimeoutNull(.016);}"),
        ("void _glfwWaitEventsTimeoutNull(double timeout)\n{\n}",
         "void _glfwWaitEventsTimeoutNull(double timeout){extern void XyoWaitInput(double);XyoWaitInput(timeout);XyoReadInput();}"),
        ("void _glfwDestroyWindowNull(_GLFWwindow* window)\n{",
         "void _glfwDestroyWindowNull(_GLFWwindow* window)\n{\n    extern void XyoReleaseBuffer(void *); XyoReleaseBuffer(window);")])
    shutil.copyfile(source/"LICENSE.md",out/"glfw-license.txt")
